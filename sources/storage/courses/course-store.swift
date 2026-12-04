import CryptoKit
import FolioCore
import FolioDomain
import Foundation

public struct CourseStore: Sendable {
    public let url: URL

    static let courseFiles = StampCache<StoredDocument<CourseFile>>()

    public init(url: URL) {
        self.url = url
    }

    public func fileURL(_ coursePath: String) -> URL { url.appending(path: coursePath) }

    var metadataURL: URL { url.appending(path: StandardLayout.metadataFolder) }
    public var courseFileURL: URL { metadataURL.appending(path: StandardLayout.courseFile) }
    public var log: EventLog { EventLog(folder: metadataURL.appending(path: StandardLayout.logsFolder)) }

    @discardableResult
    public func ensureFolder(assignmentTitle: String, kinds: [AssignmentKind] = AssignmentKind.builtIn) throws -> String? {
        guard let (kind, number) = AssignmentKind.parse(title: assignmentTitle, kinds: kinds) else { return nil }
        return try ensure("\(CourseFolder.assignments.rawValue)/\(kind.folderName(number))")
    }

    private func ensure(_ path: String) throws -> String {
        try FileManager.default.createDirectory(at: url.appending(path: path), withIntermediateDirectories: true)
        return path
    }

    public func cardsURL(unit: UUID) -> URL {
        metadataURL.appending(path: StandardLayout.cardsFolder).appending(path: "\(unit.uuidString).json")
    }

    public func loadCards(unit: UUID) throws -> StoredDocument<CardFile> {
        let url = cardsURL(unit: unit)
        return FileManager.default.fileExists(atPath: url.path)
            ? try StoredDocument.read(from: url) : StoredDocument(new: CardFile(unitId: unit))
    }

    public func save(_ cards: StoredDocument<CardFile>) throws {
        try cards.write(to: cardsURL(unit: cards.model.unitId))
    }

    public func load() throws -> StoredDocument<CourseFile> {
        try Self.courseFiles.load(courseFileURL) { try StoredDocument.read(from: courseFileURL) }
    }

    public func save(_ document: StoredDocument<CourseFile>) throws {
        defer { Self.courseFiles.forget(courseFileURL) }
        try document.write(to: courseFileURL)
    }

    // iCloud가 남긴 충돌 사본을 지금 문서에 합쳐 쓰고 해결됨으로 표시한다. 사본은 지우지 않는다. 합치기가 같은 항목에서
    // 잘못 고른 쪽이 있어도 파일의 다른 버전에서 되찾을 수 있게 하기 위해서다. 아직 내려받지 않아 읽지 못한 사본은
    // 남겨 두고 다음에 다시 합친다. 합친 사본이 있으면 true다.
    @discardableResult
    public func resolveConflicts() throws -> Bool {
        let versions = CoordinatedFile.unresolvedConflicts(courseFileURL)
        guard !versions.isEmpty else { return false }
        var doc = try load()
        var merged: [NSFileVersion] = []
        for version in versions {
            guard let other = try? StoredDocument<CourseFile>.read(from: version.url) else { continue }
            doc.model = doc.model.merged(with: other.model)
            merged.append(version)
        }
        guard !merged.isEmpty else { return false }
        try save(doc)
        for version in merged { version.isResolved = true }
        return true
    }

    public enum ConflictCopies: Sendable, Equatable {
        case none
        case here
        // 아직 iCloud에 있는 사본이 있다. 그 사본을 읽으면 내려받을 때까지 부른 스레드가 멈춘다.
        case away
    }

    public var conflictCopies: ConflictCopies {
        let versions = CoordinatedFile.unresolvedConflicts(courseFileURL)
        if versions.isEmpty { return .none }
        return versions.allSatisfy(\.hasLocalContents) ? .here : .away
    }

    // 사본을 읽어서 내려받게 한다. 내려받을 때까지 기다리므로 main actor 밖에서 부른다.
    public func fetchConflictCopies() {
        for version in CoordinatedFile.unresolvedConflicts(courseFileURL) where !version.hasLocalContents {
            _ = try? CoordinatedFile.read(version.url)
        }
    }

    public func refreshMaterials(in file: inout CourseFile, device: DeviceID, now: Date) throws {
        let scanned = ScannedEntry.materials(in: try FolderTree(contentsOf: url, depth: IndexRules.courseFolderDepth))
        file.materials = try MaterialTracking.reconcile(
            file.materials, with: scanned, folderRoles: file.course.folderRoles,
            io: trackingIO, device: device, now: now
        )
    }

    var trackingIO: TrackingIO {
        let root = url.standardizedFileURL
        let rootPath = root.path(percentEncoded: false)
        return TrackingIO(
            resolveBookmark: { material in
                guard let data = material.bookmark else { return nil }
                var stale = false
                guard let resolved = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return nil }
                let path = resolved.standardizedFileURL.path(percentEncoded: false)
                guard path.hasPrefix(rootPath) else { return nil }
                return String(path.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            },
            hash: { try FileHash.trackedSHA256(of: root.appending(path: $0)) },
            makeBookmark: { try? root.appending(path: $0).bookmarkData() }
        )
    }
}
