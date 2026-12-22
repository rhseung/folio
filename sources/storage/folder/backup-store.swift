import FolioCore
import FolioDomain
import Foundation

#if os(macOS)
public struct BackupStore: Sendable {
    public enum Failure: Error, Equatable {
        case insideGIST(String)
        case courseNotInBackup(String)
        case targetExists(String)
        case tool(String)
    }

    public struct Archive: Sendable, Equatable {
        public var url: URL
        public var day: LocalDate
        public var isClone: Bool { url.pathExtension != BackupStore.zipExtension }
    }

    public struct Created: Sendable, Equatable {
        public var url: URL
        public var skipped: Int
    }

    public let gist: GISTStore
    public let folder: URL
    var isEvicted: @Sendable (String) -> Bool = { BackupStore.isDataless($0) }

    static let prefix = "Folio-"
    static let zipExtension = "zip"

    public init(gist: GISTStore, folder: URL) {
        self.gist = gist
        self.folder = folder
    }

    func checkFolder() throws {
        let root = gist.url.standardizedFileURL.path + "/"
        guard !(folder.standardizedFileURL.path + "/").hasPrefix(root) else { throw Failure.insideGIST(folder.path) }
    }

    public var clones: Bool {
        var probe = folder.standardizedFileURL
        while !FileManager.default.fileExists(atPath: probe.path), probe.pathComponents.count > 1 { probe.deleteLastPathComponent() }
        guard let a = try? gist.url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier,
            let b = try? probe.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier
        else { return false }
        return a.isEqual(b)
    }

    public func target(for day: LocalDate) -> URL { target(for: day, clone: clones) }

    func target(for day: LocalDate, clone: Bool) -> URL {
        folder.appending(path: "\(Self.prefix)\(day)" + (clone ? "" : ".\(Self.zipExtension)"))
    }

    public func archives() -> [Archive] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.compactMap { name in
            guard name.hasPrefix(Self.prefix) else { return nil }
            var stem = name.dropFirst(Self.prefix.count)
            if stem.hasSuffix("." + Self.zipExtension) { stem = stem.dropLast(Self.zipExtension.count + 1) }
            guard let day = LocalDate(String(stem)) else { return nil }
            return Archive(url: folder.appending(path: name), day: day)
        }
        .sorted { $0.day > $1.day }
    }

    @discardableResult
    public func backUp(today: LocalDate, dailyDays: Int, calendar: Calendar) throws -> Created {
        try backUp(today: today, dailyDays: dailyDays, calendar: calendar, clone: clones)
    }

    func backUp(today: LocalDate, dailyDays: Int, calendar: Calendar, clone: Bool) throws -> Created {
        try checkFolder()
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = target(for: today, clone: clone)
        let partial = folder.appending(path: ".\(UUID().uuidString).partial")
        defer { try? fm.removeItem(at: partial) }
        var skipped = 0
        if clone {
            try fm.createDirectory(at: partial, withIntermediateDirectories: true)
            skipped = try Self.cloneTree(gist.url.path(percentEncoded: false), into: partial.path(percentEncoded: false), skip: isEvicted)
        } else {
            try zipNotes(to: partial)
        }
        if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
        try fm.moveItem(at: partial, to: target)

        let keep = BackupRetention.keep(archives().map(\.day), today: today, dailyDays: dailyDays, calendar: calendar)
        for old in archives() where !keep.contains(old.day) { try fm.removeItem(at: old.url) }
        return Created(url: target, skipped: skipped)
    }

    // FileManager의 URL과 경로 API는 이름을 NFD로 바꾸므로, NFC로 저장한 한국어 파일 이름이 다른 바이트로 돌아온다.
    // 그래서 경로 문자열과 mkdir, copyfile을 쓴다. iCloud가 비운 파일을 내려받지 않고 건너뛰도록 한 번에 재귀 복사하지
    // 않고 항목마다 복사한다. 렉처 몇 GB를 받으면 백업이 멈추고 디스크가 다시 찬다.
    static func cloneTree(_ source: String, into target: String, skip: (String) -> Bool = { _ in false }) throws -> Int {
        var skipped = 0
        for name in try FileManager.default.contentsOfDirectory(atPath: source) {
            let from = source + "/" + name, to = target + "/" + name
            var info = stat()
            guard lstat(from, &info) == 0 else { throw posixFailure(from) }
            if info.st_mode & S_IFMT == S_IFDIR {
                guard mkdir(to, 0o755) == 0 else { throw posixFailure(to) }
                skipped += try cloneTree(from, into: to, skip: skip)
            } else if skip(from) {
                skipped += 1
            } else {
                guard copyfile(from, to, nil, copyfile_flags_t(COPYFILE_CLONE | COPYFILE_NOFOLLOW)) == 0 else { throw posixFailure(from) }
            }
        }
        return skipped
    }

    // errno를 글로 바꾸면 화면이 디스크가 가득 찬 것을 알아보지 못하므로 POSIX 오류 그대로 던진다.
    static func posixFailure(_ path: String) -> any Error {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO, userInfo: [NSFilePathErrorKey: path])
    }

    private func zipNotes(to archive: URL) throws {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appending(path: "folio-backup-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: staging) }
        let root = staging.appending(path: gist.url.lastPathComponent)
        try copyIfPresent(gist.url.appending(path: StandardLayout.metadataFolder), to: root.appending(path: StandardLayout.metadataFolder))
        for course in try gist.courseStores() {
            for sub in [CourseFolder.notes, .ink, .metadata] {
                try copyIfPresent(
                    course.url.appending(path: sub.rawValue), to: root.appending(path: relative(course)).appending(path: sub.rawValue))
            }
        }
        // ditto는 임시 폴더 안에서만 읽고 쓰고, 백업 폴더로는 이 프로세스가 옮긴다. 샌드박스 Mac 앱에서 사용자가 고른 백업
        // 폴더의 접근 권한은 이 프로세스가 연 것이라, 자식 프로세스가 물려받는다고 기댈 수 없다.
        let zipped = staging.appending(path: archive.lastPathComponent)
        try Self.ditto(["-c", "-k", "--sequesterRsrc", "--keepParent", root.path, zipped.path])
        try fm.moveItem(at: zipped, to: archive)
    }

    public func restore(course: CourseStore, from archive: Archive, to target: URL) throws {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: target.path) else { throw Failure.targetExists(target.path) }
        let scratch = fm.temporaryDirectory.appending(path: "folio-restore-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: scratch) }
        let source: URL
        if archive.isClone {
            source = archive.url.appending(path: relative(course))
        } else {
            let copy = fm.temporaryDirectory.appending(path: "folio-restore-\(UUID().uuidString).zip")
            defer { try? fm.removeItem(at: copy) }
            try fm.copyItem(at: archive.url, to: copy)
            try Self.ditto(["-x", "-k", copy.path, scratch.path])
            source = scratch.appending(path: gist.url.lastPathComponent).appending(path: relative(course))
        }
        guard fm.fileExists(atPath: source.path) else { throw Failure.courseNotInBackup(relative(course)) }
        try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        let to = target.path(percentEncoded: false)
        guard mkdir(to, 0o755) == 0 else { throw Self.posixFailure(to) }
        _ = try Self.cloneTree(source.path(percentEncoded: false), into: to)
    }

    private func relative(_ course: CourseStore) -> String {
        String(course.url.standardizedFileURL.path.dropFirst(gist.url.standardizedFileURL.path.count + 1))
    }

    private func copyIfPresent(_ source: URL, to target: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.path) else { return }
        try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: source, to: target)
    }

    static func isDataless(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && info.st_flags & UInt32(SF_DATALESS) != 0
    }

    static func ditto(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = arguments
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure.tool(String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
        }
    }
}

extension BackupStore.Failure: ExplainedError {
    public var reason: ErrorReason {
        switch self {
        case .targetExists: .exists
        case .insideGIST, .courseNotInBackup, .tool: .unknown(code: ErrorTrace(self).text)
        }
    }
}
#endif
