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

    public func append<E: LogEvent>(_ event: E, device: DeviceID, at date: Date, id: UUID = UUID()) throws {
        let line = Line(schemaVersion: Self.schemaVersion, id: id, at: date, device: device, type: E.type, data: event)
        try CoordinatedFile.append(JSONFormat.lineEncoder.encode(line) + Data("\n".utf8), to: fileURL(for: device))
    }

    public func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == StandardLayout.logExtension }
    }

    // 시각이 같은 줄은 기기 순으로, 한 기기의 줄은 파일에 쓴 차례로 놓는다. 한 기기가 같은 순간에 쓴 줄(답을 무르고 곧바로 다시
    // 넘긴 줄)의 앞뒤가 읽을 때마다 바뀌면 안 된다.
    public func readAll() throws -> [LoggedEvent] {
        try files().flatMap { file in
            try CoordinatedFile.read(file)
                .split(separator: UInt8(ascii: "\n"))
                .compactMap { try? JSONFormat.decoder.decode(Line<JSONValue>.self, from: Data($0)) }
                .enumerated()
                .map {
                    (
                        line: $0.offset,
                        event: LoggedEvent(
                            id: $0.element.id, at: $0.element.at, device: $0.element.device, type: $0.element.type, data: $0.element.data)
                    )
                }
        }
        .sorted { ($0.event.at, $0.event.device.uuidString, $0.line) < ($1.event.at, $1.event.device.uuidString, $1.line) }
        .map(\.event)
    }
}
