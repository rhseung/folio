import FolioCore
import Foundation

// MetricKit 보고 하나다. 원문 JSON은 경로를 지우고(`DiagnosticRedaction`) 호출 스택을 갈래 하나로 줄여(`DiagnosticTrim`) 두어,
// 내보낸 파일로 호출 스택까지 볼 수 있게 한다.
public struct DiagnosticRecord: Codable, Hashable, Sendable, Identifiable {
    public enum Source: String, Codable, Sendable {
        case diagnostic
        case metric
        // 앱이 스스로 잡은 멈춤이다(`HangReport`).
        case watchdog
        case error
    }

    // v2부터 호출 스택을 줄여 둔다. v1 파일은 그대로 읽히고, 기기에 남은 v1 보고는 `trimmed()`로 다시 쓴다.
    public static let schemaVersion = 2

    public var schemaVersion = DiagnosticRecord.schemaVersion
    public var id: UUID
    public var source: Source
    public var received: Date
    public var span: DateInterval
    public var payload: JSONValue

    public init(source: Source, received: Date, span: DateInterval, payload: JSONValue, id: UUID = UUID()) {
        self.id = id
        self.source = source
        self.received = received
        self.span = span
        self.payload = DiagnosticRedaction.redact(DiagnosticTrim.trim(payload))
    }

    public init(source: Source, received: Date, span: DateInterval, json: Data, id: UUID = UUID()) throws {
        self.init(source: source, received: received, span: span, payload: try JSONValue(json: json), id: id)
    }

    private init(fields: Fields, payload: JSONValue) {
        (schemaVersion, id, source, received, span) = (fields.schemaVersion, fields.id, fields.source, fields.received, fields.span)
        self.payload = payload
    }

    private struct Fields: Decodable {
        var schemaVersion: Int
        var id: UUID
        var source: Source
        var received: Date
        var span: DateInterval
    }

    // 저장한 보고를 읽는다. payload를 `JSONDecoder`로 `JSONValue`로 읽으면 몇 MB짜리 보고에 몇 초가 걸리므로(`JSONValue(json:)`)
    // payload만 따로 읽는다. 저장할 때 이미 지우고 줄였으므로 다시 하지 않는다.
    public static func decode(_ data: Data, using decoder: JSONDecoder) throws -> DiagnosticRecord {
        let fields = try decoder.decode(Fields.self, from: data)
        return DiagnosticRecord(fields: fields, payload: try JSONValue(json: data)["payload"] ?? .null)
    }

    public var isTrimmed: Bool { schemaVersion >= Self.schemaVersion }

    public func trimmed() -> DiagnosticRecord {
        var record = self
        record.payload = DiagnosticTrim.trim(payload)
        record.schemaVersion = Self.schemaVersion
        return record
    }

    public var events: [DiagnosticEvent] {
        switch source {
        case .diagnostic: diagnosticEvents
        case .metric: metricEvents
        case .watchdog: watchdogEvents
        case .error: errorEvents
        }
    }

    // 앱이 스스로 잡은 멈춤은 250ms부터 남아 자주 생긴다. 오류는 일어난 때 이미 창으로 보였다. 그래서 둘은 오늘 화면에
    // 알리지 않고 설정의 목록에만 둔다.
    public var notifies: Bool { source != .watchdog && source != .error }

    // MetricKit은 하루 치를 묶어 보낼 수 있다. 그래도 화면에서는 보고를 받은 구간의 끝이 일어난 때에 가장 가깝다.
    var date: Date { span.end }

    var diagnosticEvents: [DiagnosticEvent] {
        let groups: [(key: String, kind: DiagnosticEvent.Kind)] = [  // strings: data, MetricKit JSON keys
            ("crashDiagnostics", .crash), ("hangDiagnostics", .hang), ("cpuExceptionDiagnostics", .cpu),
            ("diskWriteExceptionDiagnostics", .diskWrite),
        ]
        return groups.flatMap { group -> [DiagnosticEvent] in
            guard case .array(let items) = payload[group.key] else { return [] }
            return items.map { item in
                let meta = item["diagnosticMetaData"]
                return DiagnosticEvent(
                    kind: group.kind, date: date, appVersion: meta?["appVersion"]?.text,
                    detail: Self.detail(group.kind, meta: meta))
            }
        }
    }

    // 하루 치 지표에서는 메모리 한도를 넘어 꺼진 횟수만 사건으로 본다. 최대 메모리는 그날 하루에 쓴 양이라 함께 적는다.
    var metricEvents: [DiagnosticEvent] {
        let exits = payload["applicationExitMetrics"]
        let count = ["foregroundExitData", "backgroundExitData"]  // strings: data, MetricKit JSON keys
            .compactMap { exits?[$0]?["cumulativeMemoryResourceLimitExitCount"]?.int }.reduce(0, +)
        guard count > 0 else { return [] }
        let version = payload["metaData"]?["appVersion"]?.text ?? payload["appVersion"]?.text
        return [
            DiagnosticEvent(
                kind: .memory, date: date, appVersion: version, detail: payload["memoryMetrics"]?["peakMemoryUsage"]?.text, count: count)
        ]
    }

    var watchdogEvents: [DiagnosticEvent] {
        guard let hang = payload[HangReport.key] else { return [] }
        let duration = hang["hangDuration"]?.text
        let web = hang["thread"]?.text == HangReport.Origin.web.rawValue
        let detail = web ? duration.map { "\($0), WebContent" } : duration  // strings: data, process name
        return [DiagnosticEvent(kind: .hang, date: date, appVersion: hang["appVersion"]?.text, detail: detail)]
    }

    static func detail(_ kind: DiagnosticEvent.Kind, meta: JSONValue?) -> String? {
        switch kind {
        case .crash:
            if let name = meta?["objectiveCexceptionReason"]?["exceptionName"]?.text { return name }
            let parts = [
                meta?["exceptionType"]?.int.map { exceptionNames[$0] ?? "EXC \($0)" },  // strings: data, Mach exception name
                meta?["signal"]?.int.map { signalNames[$0] ?? "SIG \($0)" },  // strings: data, signal name
            ]
            .compactMap(\.self)
            return parts.isEmpty ? meta?["terminationReason"]?.text : parts.joined(separator: ", ")
        case .hang: return meta?["hangDuration"]?.text
        case .cpu: return meta?["totalCPUTime"]?.text
        case .diskWrite: return meta?["writesCaused"]?.text
        case .memory, .error: return nil
        }
    }

    // <mach/exception_types.h>와 <sys/signal.h>의 번호다. 크래시 보고서가 보여 주는 이름과 같게 적는다.
    static let exceptionNames: [Int: String] = [  // strings: data, Mach exception names
        1: "EXC_BAD_ACCESS", 2: "EXC_BAD_INSTRUCTION", 3: "EXC_ARITHMETIC", 4: "EXC_EMULATION", 5: "EXC_SOFTWARE",
        6: "EXC_BREAKPOINT", 10: "EXC_CRASH", 11: "EXC_RESOURCE", 12: "EXC_GUARD",
    ]
    static let signalNames: [Int: String] = [  // strings: data, signal names
        4: "SIGILL", 5: "SIGTRAP", 6: "SIGABRT", 8: "SIGFPE", 9: "SIGKILL", 10: "SIGBUS", 11: "SIGSEGV", 13: "SIGPIPE",
    ]
}

extension JSONValue {
    fileprivate var text: String? {
        switch self {
        case .string(let s) where !s.isEmpty: s
        // 1e20 같은 값은 Int로 바꾸면 멈추므로 정확히 바뀌는 값만 정수로 적는다.
        case .number(let n): Int(exactly: n).map(String.init) ?? String(n)
        default: nil
        }
    }

    fileprivate var int: Int? {
        switch self {
        case .number(let n): Int(exactly: n)
        case .string(let s): Int(s)
        default: nil
        }
    }
}

// 사용자에게 보인 오류 하나다. MetricKit 보고와 같은 목록에 보이도록 같은 꼴로 남긴다. 오류의 설명에는 파일 경로와 과목 이름이
// 들어가므로 원인의 이름과 도메인·코드만 담는다.
extension DiagnosticRecord {
    public static func error(
        _ reason: ErrorReason, trace: ErrorTrace, files: Int = 0, appVersion: String? = nil, at date: Date
    ) -> DiagnosticRecord {
        var fields: [String: JSONValue] = [
            "reason": .string(reason.key),
            "trace": .array(trace.links.map { .object(["domain": .string($0.domain), "code": .number(Double($0.code))]) }),
        ]
        if reason.isFault { fields["summary"] = .string(reason.text) }
        if files > 0 { fields["files"] = .number(Double(files)) }
        if let appVersion { fields["appVersion"] = .string(appVersion) }
        return DiagnosticRecord(source: .error, received: date, span: DateInterval(start: date, duration: 0), payload: .object(fields))
    }

    var errorEvents: [DiagnosticEvent] {
        var links: [String] = []
        if case .array(let items) = payload["trace"] {
            links = items.compactMap { item in item["domain"]?.text.map { "\($0) \(item["code"]?.text ?? "")" } }
        }
        let detail = [payload["summary"]?.text, links.first].compactMap(\.self).joined(separator: " · ")
        return [
            DiagnosticEvent(
                kind: .error, date: date, appVersion: payload["appVersion"]?.text, detail: detail.isEmpty ? nil : detail,
                count: payload["files"]?.int ?? 1)
        ]
    }
}
