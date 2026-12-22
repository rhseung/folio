import CryptoKit
import FolioDomain
import Foundation

public struct GISTStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func fileURL(_ coursePath: String) -> URL { url.appending(path: coursePath) }

    var metadataURL: URL { url.appending(path: StandardLayout.metadataFolder) }
    public var transcriptURL: URL { metadataURL.appending(path: StandardLayout.transcriptFile) }
    public var catalogURL: URL { metadataURL.appending(path: StandardLayout.catalogFile) }

    public var settingsURL: URL { metadataURL.appending(path: StandardLayout.settingsFile) }
    // 과목에 속하지 않는 기록이다. 과목 밖 Claude 대화의 사용량이 여기에 남는다.
    public var log: EventLog { EventLog(folder: metadataURL.appending(path: StandardLayout.logsFolder)) }

    public func history(now: Date, calendar: Calendar) throws -> History { try log.readAll().history(now: now, calendar: calendar) }

    public func loadSettings() throws -> StoredDocument<Settings> {
        FileManager.default.fileExists(atPath: settingsURL.path)
            ? try StoredDocument.read(from: settingsURL) : StoredDocument(new: Settings())
    }

    public func loadCatalog() throws -> StoredDocument<Catalog> {
        try StoredDocument.read(from: catalogURL)
    }

    public func save(_ catalog: StoredDocument<Catalog>) throws {
        try catalog.write(to: catalogURL)
    }

    public func save(_ settings: StoredDocument<Settings>) throws {
        try settings.write(to: settingsURL)
    }

    public func allCourses() throws -> [Course] {
        try courseStores().map { try $0.load().model.course }
    }

    public func write(_ result: NotionImportResult) throws -> [String] {
        for existing in [transcriptURL, catalogURL] where FileManager.default.fileExists(atPath: existing.path) {
            throw MoveJournal.Failure.targetExists(existing.lastPathComponent)
        }
        try StoredDocument(new: result.catalog).write(to: catalogURL)
        try StoredDocument(new: result.transcript).write(to: transcriptURL)
        var skipped: [String] = []
        for (folder, file) in result.courseFiles.sorted(by: { $0.key < $1.key }) {
            let store = CourseStore(url: url.appending(path: folder))
            if FileManager.default.fileExists(atPath: store.courseFileURL.path) {
                skipped.append(folder)
            } else {
                try store.save(StoredDocument(new: file))
            }
        }
        return skipped
    }

    public func readTree() throws -> FolderTree {
        try FolderTree(contentsOf: url)
    }

    public func cleanupPlan(skip: Set<String> = [], labs: [String: [String: Int]] = [:], labWeeks: [String: [Int: Int]] = [:]) throws
        -> CleanupPlan
    {
        let root = url.standardizedFileURL.path
        var exams: [String: [Exam]] = [:]
        for store in try courseStores() {
            guard let file = try? store.load().model else { continue }
            exams[String(store.url.standardizedFileURL.path.dropFirst(root.count + 1))] = file.exams
        }
        return CleanupPlanner.plan(
            try readTree(), skip: skip, labs: labs, labWeeks: labWeeks,
            selfMade: try MoveJournal.selfMadePaths(in: url), exams: exams, kinds: try loadSettings().model.assignmentKindTable)
    }

    public func backup(into directory: URL, now: Date) throws -> URL {
        let stamp = now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted))
        let target = directory.appending(path: "GIST-\(stamp)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: url, to: target)
        return target
    }

    public func layoutIssues() throws -> [LayoutIssue] {
        LayoutCheck.issues(in: try readTree(), kinds: try loadSettings().model.assignmentKindTable)
    }

    public func loadTranscript() throws -> StoredDocument<Transcript> {
        try StoredDocument.read(from: transcriptURL)
    }

    public func save(_ transcript: StoredDocument<Transcript>) throws {
        try transcript.write(to: transcriptURL)
    }

    // 파일을 쓰지 않으므로 main actor 밖에서 불러도 된다. `fetchingConflicts`는 아직 iCloud에 있는 충돌 사본을 내려받을 때까지
    // 기다리므로 main actor에서는 켜지 않는다.
    public func read(fetchingConflicts: Bool = false, isAway: (URL) -> Bool = FolderProbe.isAway) -> FolderReading {
        var reading = FolderReading()
        func attempt<T>(_ url: URL, named name: String? = nil, _ read: () throws -> T) -> T? {
            guard !isAway(url) else {
                reading.waiting.append(url)
                return nil
            }
            do { return try read() } catch {
                reading.failures.append(.init(file: name ?? url.lastPathComponent, error: error))
                return nil
            }
        }
        func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

        // 폴더 자체를 읽지 못하면 공유 파일이 없는 것을 새 폴더의 빈 값으로 읽지 않는다.
        let stores: [CourseStore]
        do { stores = try courseStores() } catch {
            reading.failures.append(.init(file: nil, error: error))
            return reading
        }
        reading.transcript = exists(transcriptURL) ? attempt(transcriptURL) { try loadTranscript().model } : Transcript()
        reading.catalog = exists(catalogURL) ? attempt(catalogURL) { try loadCatalog().model } : Catalog()
        reading.settings = exists(settingsURL) ? attempt(settingsURL) { try loadSettings().model } : Settings()
        func lines(of log: EventLog) -> [LoggedEvent]? {
            let files = try? log.files()
            let away = (files ?? []).filter(isAway)
            reading.waiting += away
            return files != nil && away.isEmpty ? try? log.readAll() : nil
        }
        reading.changes = lines(of: log)?.changeLines
        let courses = stores.compactMap { store -> FolderReading.Course? in
            guard !isAway(store.courseFileURL) else {
                reading.waiting.append(store.courseFileURL)
                return FolderReading.Course(store: store, document: nil, studyEvents: nil, conflicts: .none)
            }
            if fetchingConflicts { store.fetchConflictCopies() }
            guard let document = attempt(store.courseFileURL, named: store.url.lastPathComponent, { try store.load() }) else { return nil }
            let events = lines(of: store.log)?.filter { StudyLog.types.contains($0.type) }
            return FolderReading.Course(store: store, document: document, studyEvents: events, conflicts: store.conflictCopies)
        }
        reading.courses = courses
        return reading
    }

    // file presenter는 폴더를 연 경로와 다른 꼴의 경로를 준다. `/private/tmp/…`로 연 폴더의 변경이 `/tmp/…`로 온다(macOS 27에서
    // 확인했다). 폴더 밖의 경로는 nil이다.
    public func relativePath(of file: URL) -> String? {
        func spellings(_ url: URL) -> [String] {
            let paths = [url.path(percentEncoded: false), url.standardizedFileURL.path(percentEncoded: false)]
            return paths.flatMap { path in
                let trimmed = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
                return [trimmed, trimmed.hasPrefix(Self.privatePrefix) ? String(trimmed.dropFirst(Self.privatePrefix.count - 1)) : trimmed]
            }
        }
        let roots = spellings(url) + spellings(url.resolvingSymlinksInPath())
        for path in spellings(file) {
            for root in roots {
                if path == root { return "" }
                if path.hasPrefix(root + "/") { return String(path.dropFirst(root.count + 1)) }
            }
        }
        return nil
    }

    private static let privatePrefix = "/private/"

    public func courseStores() throws -> [CourseStore] {
        let fm = FileManager.default
        func folders(_ path: String) -> [String] {
            ((try? fm.contentsOfDirectory(atPath: url.appending(path: path).path)) ?? []).filter { !$0.hasPrefix(".") }.sorted().map {
                "\(path)/\($0)"
            }
        }
        let terms = try fm.contentsOfDirectory(atPath: url.path).filter { SemesterFolder(name: $0) != nil }.sorted()
        return (terms + folders(StandardLayout.creditedFolder))
            .flatMap(folders)
            .map { CourseStore(url: url.appending(path: $0)) }
            .filter { fm.fileExists(atPath: $0.courseFileURL.path) }
    }
}
