import FolioCore
import FolioDomain
import Foundation

// 사용량 화면이 그리는 한 기간의 값이다. 관리자 키가 있으면 Anthropic이 집계한 금액(센트)으로, 없으면 이 기기들의 기록에서 센
// 토큰으로 만든다. 두 경우 모두 같은 모양이라 화면은 단위만 보고 그린다.
public struct UsageSummary: Sendable, Equatable {
    public enum Unit: Sendable, Equatable { case cents, tokens }

    public struct Day: Sendable, Equatable, Identifiable {
        public var date: Date
        public var parts: [Part]
        // Anthropic의 집계가 아직 이 날까지 오지 않았다. 값이 모자랄 수 있다.
        public var partial = false
        public var id: Date { date }

        public init(date: Date, parts: [Part], partial: Bool = false) {
            self.date = date
            self.parts = parts
            self.partial = partial
        }

        public var total: Double { parts.reduce(0) { $0 + $1.value } }
    }

    public struct Part: Sendable, Equatable, Identifiable {
        public var id: String
        public var value: Double

        public init(id: String, value: Double) {
            self.id = id
            self.value = value
        }
    }

    public enum TokenKind: String, Sendable, CaseIterable { case input, cacheWrite, cacheRead, output }

    public var unit: Unit
    public var start: Date
    public var end: Date
    public var days: [Day] = []
    // 많이 쓴 모델부터다.
    public var models: [Part] = []
    public var kinds: [TokenKind: Double] = [:]
    // 작업마다 쓴 토큰이다. Anthropic은 작업을 모르므로 늘 이 기기들의 기록에서 센다.
    public var tasks: [ClaudeTask: Int] = [:]
    public var requests = 0
    public var tokens = 0
    public var cacheReadTokens = 0
    public var inputTokens = 0
    // 바로 앞 기간에서 같은 날 수만큼 쓴 값이다.
    public var previous: Double?
    // 조직의 모든 키가 쓴 값이다. Folio의 키를 가려내지 못했으면 nil이고, 그때 `total`이 조직 전체다.
    public var organization: Double?
    public var refreshedAt: Date?

    public init(unit: Unit, start: Date, end: Date) {
        self.unit = unit
        self.start = start
        self.end = end
    }

    public var total: Double { models.reduce(0) { $0 + $1.value } }

    // 입력 가운데 캐시에서 읽은 몫이다.
    public var cacheReadShare: Double? { inputTokens > 0 ? Double(cacheReadTokens) / Double(inputTokens) : nil }

    public func dailyAverage(now: Date, calendar: Calendar) -> Double? {
        let through = min(now, end)
        guard through > start else { return nil }
        let elapsed = max(1, (calendar.dateComponents([.day], from: start, to: through).day ?? 0) + (through < end ? 1 : 0))
        return total / Double(elapsed)
    }

    // 끝나지 않은 기간을 지금 속도로 끝까지 썼을 때의 값이다.
    public func projection(now: Date, calendar: Calendar) -> Double? {
        guard now < end, let average = dailyAverage(now: now, calendar: calendar) else { return nil }
        return average * Double(calendar.dateComponents([.day], from: start, to: end).day ?? 0)
    }
}

extension UsageSummary {
    public enum Period: String, Sendable, CaseIterable {
        case thisMonth, lastMonth, last30

        // `end`는 그 기간에 들지 않는 첫 순간이다. 30일은 오늘을 넣어 센다.
        public func range(now: Date, calendar: Calendar) -> (start: Date, end: Date) {
            let month = calendar.dateInterval(of: .month, for: now)?.start ?? now
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
            switch self {
            case .thisMonth: return (month, calendar.date(byAdding: .month, value: 1, to: month) ?? now)
            case .lastMonth: return (calendar.date(byAdding: .month, value: -1, to: month) ?? now, month)
            case .last30: return (calendar.date(byAdding: .day, value: -30, to: tomorrow) ?? now, tomorrow)
            }
        }

        // 견줄 앞 기간이다. 끝나지 않은 달은 지난달의 같은 날까지와 견준다.
        public func previous(now: Date, calendar: Calendar) -> (start: Date, end: Date) {
            let (start, end) = range(now: now, calendar: calendar)
            switch self {
            case .thisMonth:
                let before = calendar.date(byAdding: .month, value: -1, to: start) ?? start
                let days = (calendar.dateComponents([.day], from: start, to: min(now, end)).day ?? 0) + 1
                return (before, min(calendar.date(byAdding: .day, value: days, to: before) ?? start, start))
            case .lastMonth: return (calendar.date(byAdding: .month, value: -1, to: start) ?? start, start)
            case .last30: return (calendar.date(byAdding: .day, value: -30, to: start) ?? start, start)
            }
        }
    }

    // 이 기기들의 기록으로 만든다. 금액은 알 수 없으므로 토큰으로 센다.
    public static func local(
        _ events: [(at: Date, event: APIUsageEvent)], from start: Date, to end: Date, previous: (start: Date, end: Date)? = nil,
        calendar: Calendar
    ) -> UsageSummary {
        var summary = UsageSummary(unit: .tokens, start: start, end: end)
        var days: [Date: [String: Double]] = [:]
        var models: [String: Double] = [:]
        var before = 0.0
        for (at, e) in events {
            let total = Double(e.usage.totalTokens)
            if let previous, at >= previous.start, at < previous.end { before += total }
            guard at >= start, at < end else { continue }
            days[calendar.startOfDay(for: at), default: [:]][e.model, default: 0] += total
            models[e.model, default: 0] += total
            let (written, read) = (e.usage.cache_creation_input_tokens ?? 0, e.usage.cache_read_input_tokens ?? 0)
            summary.kinds[.input, default: 0] += Double(e.usage.input_tokens)
            summary.kinds[.cacheWrite, default: 0] += Double(written)
            summary.kinds[.cacheRead, default: 0] += Double(read)
            summary.kinds[.output, default: 0] += Double(e.usage.output_tokens)
            summary.tasks[e.task, default: 0] += e.usage.totalTokens
            summary.requests += 1
            summary.tokens += e.usage.totalTokens
            summary.cacheReadTokens += read
            summary.inputTokens += e.usage.input_tokens + written + read
        }
        summary.days = days.map { Day(date: $0.key, parts: parts($0.value)) }.sorted { $0.date < $1.date }
        summary.models = parts(models)
        summary.previous = previous == nil ? nil : before
        return summary
    }

    // Anthropic의 집계로 만든다. `daily`는 모델로 묶은 하루치 금액, `kinds`는 토큰 종류로 묶은 금액, `usage`는 토큰 수다.
    public static func billed(
        daily: AdminAPI.Page, kinds: AdminAPI.Page, usage: AdminAPI.Page, organization: AdminAPI.Page?, previous: AdminAPI.Page?,
        from start: Date, to end: Date
    ) -> UsageSummary {
        var summary = UsageSummary(unit: .cents, start: start, end: end)
        var days: [Date: [String: Double]] = [:]
        var models: [String: Double] = [:]
        for row in daily.rows {
            guard case .string(let at)? = row["starting_at"], let date = AdminAPI.date(at), let amount = amount(row) else { continue }
            let model = string(row["group"]?["model"]) ?? ""
            days[date, default: [:]][model, default: 0] += amount
            models[model, default: 0] += amount
        }
        summary.refreshedAt = daily.refreshedAt
        summary.days = days.map { day in
            Day(date: day.key, parts: parts(day.value), partial: daily.refreshedAt.map { day.key.addingTimeInterval(86_400) > $0 } ?? false)
        }.sorted { $0.date < $1.date }
        summary.models = parts(models)
        for row in kinds.rows {
            guard let amount = amount(row), let type = string(row["group"]?["token_type"]) else { continue }
            let kind: TokenKind? =
                switch type {
                case "uncached_input_tokens": .input
                case "cache_read_input_tokens": .cacheRead
                case "output_tokens": .output
                default: type.hasPrefix("cache_creation") ? .cacheWrite : nil
                }
            if let kind { summary.kinds[kind, default: 0] += amount }
        }
        for row in usage.rows {
            let u = row["usage"]
            let written = int(u?["cache_creation"]?["ephemeral_1h_input_tokens"]) + int(u?["cache_creation"]?["ephemeral_5m_input_tokens"])
            let read = int(u?["cache_read_input_tokens"])
            summary.requests += int(u?["requests"])
            summary.tokens += int(u?["total_tokens"])
            summary.cacheReadTokens += read
            summary.inputTokens += int(u?["uncached_input_tokens"]) + written + read
        }
        summary.organization = organization.map { $0.rows.compactMap(amount).reduce(0, +) }
        summary.previous = previous.map { $0.rows.compactMap(amount).reduce(0, +) }
        return summary
    }

    static func parts(_ values: [String: Double]) -> [Part] {
        values.map { Part(id: $0.key, value: $0.value) }.sorted { ($0.value, $1.id) > ($1.value, $0.id) }
    }

    // 금액은 센트를 적은 소수 글자로 온다("41280.000000").
    static func amount(_ row: JSONValue) -> Double? { string(row["cost"]?["amount"]).flatMap(Double.init) }
    static func string(_ value: JSONValue?) -> String? { if case .string(let s)? = value { s } else { nil } }
    static func int(_ value: JSONValue?) -> Int { if case .number(let n)? = value { Int(n) } else { 0 } }
}
