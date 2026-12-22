import FolioCore
import FolioDomain
import Foundation

extension Sequence<LoggedEvent> {
    public func events<E: LogEvent>(_: E.Type) -> [(at: Date, event: E)] {
        compactMap { e in (try? e.decode(E.self)).flatMap { $0 }.map { (at: e.at, event: $0) } }
    }

    // 넘긴 줄은 줄의 ID를 함께 든다. 무른 줄이 그 ID로 넘긴 줄을 가리킨다.
    private var cardFlips: [(at: Date, event: CardFlipEvent)] {
        compactMap { e in
            guard var flip = (try? e.decode(CardFlipEvent.self)).flatMap({ $0 }) else { return nil }
            flip.id = e.id
            return (e.at, flip)
        }
    }

    public var studyLog: StudyLog {
        let study = filter { StudyLog.types.contains($0.type) }
        return StudyLog(
            solves: study.events(ProblemSolveEvent.self), changes: study.events(ProblemVerdictEvent.self),
            flips: study.cardFlips, views: study.events(PageViewEvent.self), checks: study.events(PlanCheckEvent.self),
            unflips: study.events(CardUnflipEvent.self))
    }
}

extension Sequence<LoggedEvent> {
    public var changeLines: [LoggedEvent] { filter { $0.type == HistoryEvent.type || $0.type == HistorySeenEvent.type } }

    public func history(now: Date, calendar: Calendar) -> History {
        History(
            changes: compactMap { e in
                (try? e.decode(HistoryEvent.self)).flatMap { $0 }.map { HistoryEntry(id: e.id, at: e.at, device: e.device, event: $0) }
            },
            seen: events(HistorySeenEvent.self).map(\.event), now: now, calendar: calendar)
    }
}

public struct EventLog: Sendable {
    static let schemaVersion = 1

    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    func fileURL(for device: DeviceID) -> URL {
        folder.appending(path: device.uuidString).appendingPathExtension(StandardLayout.logExtension)
    }

    private struct Line<Data: Codable>: Codable {
        var schemaVersion: Int
        var id: UUID
        var at: Date
        var device: DeviceID
        var type: String
        var data: Data
    }

    @discardableResult
    public func append<E: LogEvent>(_ event: E, device: DeviceID, at date: Date, id: UUID = UUID()) throws -> LoggedEvent {
        let line = Line(schemaVersion: Self.schemaVersion, id: id, at: date, device: device, type: E.type, data: event)
        try CoordinatedFile.append(JSONFormat.lineEncoder.encode(line) + Data("\n".utf8), to: fileURL(for: device))
        return LoggedEvent(id: id, at: date, device: device, type: E.type, data: try JSONValue(json: JSONFormat.encoder.encode(event)))
    }

    public func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == StandardLayout.logExtension }
    }

    // 한 파일의 줄을 쓴 차례대로 기억한다. 줄을 더하면 크기가 바뀌어 다시 읽는다.
    static let parsed = StampCache<[LoggedEvent]>()

    // 줄 머리만 `JSONDecoder`로 읽고 `data`는 `JSONValue(json:)`로 읽는다. `JSONValue`를 `Codable`로 읽으면 노드마다 형식을
    // 하나씩 시도하고 실패를 던져서, 로그를 읽는 시간의 대부분이 여기에 들었다.
    private struct Header: Decodable {
        var schemaVersion: Int
        var id: UUID
        var at: Date
        var device: DeviceID
        var type: String
    }

    static func parse(_ file: URL) throws -> [LoggedEvent] {
        try CoordinatedFile.read(file).split(separator: UInt8(ascii: "\n")).compactMap { slice in
            let line = Data(slice)
            guard let head = try? JSONFormat.decoder.decode(Header.self, from: line), let data = try? JSONValue(json: line)["data"]
            else { return nil }
            return LoggedEvent(id: head.id, at: head.at, device: head.device, type: head.type, data: data)
        }
    }

    // 시각이 같은 줄은 기기 순으로, 한 기기의 줄은 파일에 쓴 차례로 놓는다. 한 기기가 같은 순간에 쓴 줄(답을 무르고 곧바로 다시
    // 넘긴 줄)의 앞뒤가 읽을 때마다 바뀌면 안 된다.
    public func readAll() throws -> [LoggedEvent] {
        try files().flatMap { file in
            try Self.parsed.load(file) { try Self.parse(file) }.enumerated().map { (line: $0.offset, event: $0.element) }
        }
        .sorted { ($0.event.at, $0.event.device.uuidString, $0.line) < ($1.event.at, $1.event.device.uuidString, $1.line) }
        .map(\.event)
    }
}
