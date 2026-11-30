import FolioDomain
import FolioStorage
import Foundation

// 다른 기기의 iCloud 동기화와 `folio` CLI는 `NSFileCoordinator`로 쓰고, 그렇게 쓴 변경은 file presenter에 온다. macOS는 조율하지
// 않은 쓰기도 알린다(macOS 27에서 확인했다). iPadOS와 iOS에서 오는지는 기기에서 확인하지 못했다.
final class GISTWatcher: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()
    private let gist: GISTStore
    private let changed: @Sendable (String, OutsideChange, URL) -> Void
    @MainActor private var watching = false

    init(gist: GISTStore, changed: @escaping @Sendable (String, OutsideChange, URL) -> Void) {
        presentedItemURL = gist.url
        self.gist = gist
        self.changed = changed
        super.init()
    }

    // 멈춘 동안의 변경은 오지 않는다. 멈춰 있다가 시작했으면 true를 돌려주어, 부른 쪽이 놓친 것을 다시 읽게 한다.
    @MainActor @discardableResult
    func start() -> Bool {
        guard !watching else { return false }
        watching = true
        NSFileCoordinator.addFilePresenter(self)
        return true
    }

    @MainActor
    func stop() {
        guard watching else { return }
        watching = false
        NSFileCoordinator.removeFilePresenter(self)
    }

    func presentedSubitemDidChange(at url: URL) { report(url) }

    func presentedSubitemDidAppear(at url: URL) { report(url) }

    func presentedSubitem(at oldURL: URL, didMoveTo newURL: URL) {
        report(oldURL)
        report(newURL)
    }

    // iCloud 동기화는 한 번에 파일 수천 개를 건드린다. 다시 읽을 것이 없는 변경은 main actor로 넘기지 않는다.
    private func report(_ url: URL) {
        guard let path = gist.relativePath(of: url) else { return }
        let change = OutsideChange(path: path)
        if !change.isEmpty { changed(path, change, url) }
    }
}
