import FolioDomain
import Foundation

// 이 기기의 MetricKit 보고를 둔다. GIST 폴더가 아니라 기기마다 따로 두는 폴더라서 앱이 자리를 정해 준다(`LocalFolders`).
public struct DiagnosticStore: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    static let prefix = "report-"  // strings: data, file name
    // 앱이 잡은 멈춤은 자주 생기므로 따로 이름을 붙여 오래된 것부터 지운다(`prune`).
    static let hangPrefix = "report-hang-"  // strings: data, file name
    public static let hangLimit = 100
    var seenURL: URL { url.appending(path: "seen.json") }

    struct Seen: Codable {
        var schemaVersion = 1
        var through: Date
    }

    public func add(_ records: [DiagnosticRecord]) throws {
        guard !records.isEmpty else { return }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for record in records {
            let prefix = record.source == .watchdog ? Self.hangPrefix : Self.prefix
            try Self.encoder.encode(record).write(to: url.appending(path: "\(prefix)\(record.id).json"), options: .atomic)
        }
    }

    // 앱이 잡은 멈춤은 최근 `hangLimit`개만 둔다. 이름에 시각이 없으므로 만든 시각으로 고른다.
    public func prune(keepingHangs limit: Int = DiagnosticStore.hangLimit) {
        let hangs = files().filter { $0.lastPathComponent.hasPrefix(Self.hangPrefix) }
        guard hangs.count > limit else { return }
        let made = { (file: URL) in (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast }
        for file in hangs.sorted(by: { made($0) > made($1) }).dropFirst(limit) { try? FileManager.default.removeItem(at: file) }
    }

    // 호출 스택은 프레임마다 한 단씩 깊어지므로, 들여 쓰면 깊은 줄마다 수백 칸의 공백이 붙어 줄인 보고도 5MB가 됐다. 그래서
    // 기기에는 들여 쓰지 않고 둔다. 내보내는 파일만 사람이 읽도록 들여 쓴다(`DiagnosticExport.encoder`).
    static var encoder: JSONEncoder {
        let encoder = DiagnosticExport.encoder
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    // 줄이기 전의 보고는 수십 MB여서 앱이 main actor에서 읽으면 멈춘다. 그런 파일은 `all()`이 건너뛰고 `trimOld()`가 줄인다.
    static let readLimit = 4_000_000

    // 읽지 못하는 파일은 건너뛴다. 보고 하나가 깨져도 나머지는 보여야 한다.
    public func all() -> [DiagnosticRecord] {
        files().filter { Self.size(of: $0) <= Self.readLimit }.compactMap(Self.record(at:))
            .sorted { ($0.span.end, $0.received) > ($1.span.end, $1.received) }
    }

    // v1 보고의 호출 스택을 줄여 다시 쓴다. 큰 보고를 읽으므로 main actor 밖에서 부르고, 메모리를 아끼려고 하나씩 읽는다.
    // 다시 쓴 보고가 있으면 true다.
    @discardableResult
    public func trimOld() -> Bool {
        var trimmed = false
        for file in files() {
            guard let record = Self.record(at: file), !record.isTrimmed else { continue }
            if (try? Self.encoder.encode(record.trimmed()).write(to: file, options: .atomic)) != nil { trimmed = true }
        }
        return trimmed
    }

    private func files() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(Self.prefix) && $0.pathExtension == "json" }
    }

    private static func size(of file: URL) -> Int { (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0 }

    private static func record(at file: URL) -> DiagnosticRecord? {
        (try? Data(contentsOf: file)).flatMap { try? DiagnosticRecord.decode($0, using: DiagnosticExport.decoder) }
    }

    public var seenThrough: Date? {
        (try? Data(contentsOf: seenURL)).flatMap { try? DiagnosticExport.decoder.decode(Seen.self, from: $0).through }
    }

    public func markSeen(through date: Date) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try DiagnosticExport.encoder.encode(Seen(through: date)).write(to: seenURL, options: .atomic)
    }

    public func removeAll() throws {
        let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix(Self.prefix) { try FileManager.default.removeItem(at: file) }
    }
}
