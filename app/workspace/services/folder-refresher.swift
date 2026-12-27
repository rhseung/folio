import FolioCore
import FolioDomain
import FolioStorage
import Foundation

// 앱 밖의 변경(다른 기기의 iCloud 동기화, `folio` CLI)을 받아 열린 화면에 반영한다.
@MainActor
final class FolderRefresher {
    // iCloud 동기화는 많은 파일을 건드리므로 한 묶음마다 한 번만 반영한다.
    static let batchDelay = Duration.seconds(1)
    // 이 앱의 쓰기도 file presenter로 돌아온다. 쓴 뒤 이 시간 안에 같은 경로로 온 변경은 이 앱의 것으로 본다.
    static let ownWriteWindow: TimeInterval = 2
    // 아직 iCloud에 있어 읽지 못한 파일이 있으면 간격을 늘려 가며 다시 본다. 내려받기가 끝난 것을 file presenter가 알리지
    // 않아도 읽게 하기 위해서다.
    static let firstRetry = Duration.seconds(2)
    static let lastRetry = Duration.seconds(60)

    private weak var workspace: Workspace?
    private var watcher: GISTWatcher?
    // 받은 변경과 그 경로, 받은 시각이다. 반영할 때 이 앱의 쓰기를 한 번 더 거른다. 제안은 main actor 밖에서 쓰고 경로를 쓴
    // 뒤에야 알리므로(`wrote`), file presenter의 변경이 그 알림보다 먼저 올 수 있기 때문이다.
    private struct Arrival {
        var path: String
        var change: OutsideChange
        var at: Date
    }
    private var arrived: [Arrival] = []
    var pending: OutsideChange { arrived.reduce(into: []) { $0.formUnion($1.change) } }
    private var ownWrites: [String: Date] = [:]
    // 아직 iCloud에 있는 노트와 카드다. 열린 화면은 이 파일들을 main actor에서 읽으므로, 다 받은 뒤에 다시 읽게 한다.
    private(set) var awaited: [URL: OutsideChange] = [:]
    // 읽지 못한 문서가 남아 있다.
    private var folderWaits = false
    var isAway: (URL) -> Bool = FolderProbe.isAway
    private var batchTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var retryDelay = FolderRefresher.firstRetry
    private var reading = false
    private var wanted = false

    init(workspace: Workspace) {
        self.workspace = workspace
    }

    var isSettled: Bool { !reading && !wanted }

    func watch(_ gist: GISTStore) {
        watcher?.stop()
        batchTask?.cancel()
        retryTask?.cancel()
        retryTask = nil
        arrived = []
        ownWrites = [:]
        awaited = [:]
        folderWaits = false
        retryDelay = Self.firstRetry
        let watcher = GISTWatcher(gist: gist) { [weak self] path, change, file in
            Task { @MainActor in self?.changed(path, change, file: file) }
        }
        watcher.start()
        self.watcher = watcher
    }

    // 감시를 멈춘 동안에는 변경이 오지 않으므로, 다시 시작할 때 노트와 카드도 다시 읽게 한다. 문서는 감시가 이어진 동안에도
    // 놓친 변경이 있을 수 있어 앱이 앞으로 올 때마다 읽어 본다.
    func resume() {
        guard let workspace, workspace.gist != nil else { return }
        if watcher?.start() == true { workspace.reread([.notes, .study]) }
        refresh()
    }

    // 백그라운드에 file presenter를 남겨 두면 같은 파일을 조율해 쓰는 프로세스가 멈출 수 있고, 시스템이 앱을 끝낼 수 있다
    // (Apple의 `NSFilePresenter` 문서).
    func pause() { watcher?.stop() }

    func wrote(_ paths: [String]) {
        let now = Date.now
        ownWrites = ownWrites.filter { now.timeIntervalSince($0.value) < Self.ownWriteWindow }
        for path in paths { ownWrites[path.hasSuffix("/") ? String(path.dropLast()) : path] = now }
    }

    func wrote(_ file: URL) {
        if let path = workspace?.gist?.relativePath(of: file) { wrote([path]) }
    }

    func changed(_ path: String, _ change: OutsideChange, file: URL? = nil) {
        guard let workspace else { return }
        if isOwn(path, at: .now) { return }
        // 이 기기의 기록 파일은 이 앱만 쓴다. `folio` CLI는 기기 ID가 따로 있다.
        if (path as NSString).lastPathComponent == "\(workspace.device.uuidString).\(StandardLayout.logExtension)" { return }
        // 문서는 `refresh`가 main actor 밖에서 읽으면서 같은 것을 확인한다.
        if let file, !change.contains(.folder), isAway(file) {
            awaited[file, default: []].formUnion(change)
            retryIfWaiting()
            return
        }
        collect(change, path: path)
    }

    // main actor에서 읽을 파일을 받아 지금 읽을 수 있는 것만 돌려준다. 아직 iCloud에 있는 파일을 읽으면 내려받을 때까지 화면이
    // 멈추고, 앱을 켜는 중이면 iOS가 앱을 끝낸다. 그런 파일은 내려받기를 청해 두고, 다 받으면 `change`를 다시 읽게 한다.
    func readable(_ files: [URL], rereading change: OutsideChange) -> [URL] {
        let away = Set(files.filter(isAway))
        guard !away.isEmpty else { return files }
        for file in away { awaited[file, default: []].formUnion(change) }
        retryIfWaiting()
        return files.filter { !away.contains($0) }
    }

    private func isOwn(_ path: String, at time: Date) -> Bool {
        ownWrites[path].map { abs(time.timeIntervalSince($0)) < Self.ownWriteWindow } ?? false
    }

    private func collect(_ change: OutsideChange, path: String) {
        arrived.append(Arrival(path: path, change: change, at: .now))
        batchTask?.cancel()
        batchTask = Task { [weak self] in
            try? await Task.sleep(for: Self.batchDelay)
            guard !Task.isCancelled, let self else { return }
            let changes = arrived.filter { !isOwn($0.path, at: $0.at) }.reduce(into: OutsideChange()) { $0.formUnion($1.change) }
            arrived = []
            self.workspace?.reread(changes.intersection([.notes, .study]))
            if changes.contains(.folder) { refresh() }
        }
    }

    // 폴더를 main actor 밖에서 읽어 바뀐 것만 반영한다. 아직 iCloud에 있는 파일이나 오래 걸리는 읽기가 화면을 멈추지 않는다.
    func refresh() {
        guard let workspace, let gist = workspace.gist else { return }
        guard !reading else {
            wanted = true
            return
        }
        reading = true
        wanted = false
        let before = workspace.shown
        Task {
            let read = await Self.read(gist)
            reading = false
            guard let workspace = self.workspace else { return }
            if workspace.gist?.url == gist.url, workspace.shown == before {
                if Breadcrumbs.shared.during("refresh", { workspace.show(read) }) {  // strings: data, breadcrumb
                    workspace.reread([.folder, .notes, .study])
                    workspace.recoverRecordings()
                }
                folderWaits = !read.waiting.isEmpty
                retryIfWaiting()
            } else {
                // 읽는 동안 이 앱이 쓰거나 다른 폴더를 열었다. 읽은 값이 화면보다 옛것일 수 있어 버리고 다시 읽는다.
                wanted = true
            }
            if wanted { refresh() }
        }
    }

    private func retryIfWaiting() {
        guard folderWaits || !awaited.isEmpty else {
            retryDelay = Self.firstRetry
            return
        }
        guard retryTask == nil else { return }
        let delay = retryDelay
        retryDelay = min(delay * 2, Self.lastRetry)
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            retryTask = nil
            checkWaiting()
        }
    }

    func checkWaiting() {
        let downloaded = awaited.filter { !isAway($0.key) }
        for file in downloaded.keys { awaited[file] = nil }
        // 내려받기가 이어지는 동안에는 간격을 늘리지 않는다. 늘리면 받은 카드가 1분 뒤에야 보일 수 있다.
        if !downloaded.isEmpty { retryDelay = Self.firstRetry }
        for (file, change) in downloaded { collect(change, path: workspace?.gist?.relativePath(of: file) ?? file.path) }
        if folderWaits { refresh() } else { retryIfWaiting() }
    }

    // 읽기가 오래 걸려도 Swift 동시성이 함께 쓰는 스레드를 잡지 않도록 따로 둔 queue에서 한 번에 하나씩 읽는다.
    nonisolated private static let queue = DispatchQueue(label: "me.rhseung.folio.folder-refresher", qos: .userInitiated)

    nonisolated private static func read(_ gist: GISTStore) async -> FolderReading {
        await withCheckedContinuation { done in
            queue.async { done.resume(returning: gist.read(fetchingConflicts: true)) }
        }
    }
}
