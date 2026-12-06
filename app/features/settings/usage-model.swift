import FolioAI
import FolioCore
import FolioDomain
import Foundation
import Observation

// 설정의 모델 탭에 있는 사용량 영역이다. 값은 `Workspace.usage`가 주고, 여기서는 화면이 바로 그릴 글자와 몫으로 바꾼다.
@MainActor @Observable
final class UsageModel {
    struct Row: Identifiable {
        let id: String
        let name: String
        var logo: String?
        // 가장 큰 줄을 1로 본 막대의 길이다.
        let share: Double
        let value: String
        // 도표와 같은 색을 쓰는 줄의 차례다.
        var series: Int?
    }

    struct Bar: Identifiable {
        let id: String
        let day: Date
        let series: String
        let value: Double
        let partial: Bool
    }

    let workspace: Workspace
    private(set) var period = UsageSummary.Period.thisMonth
    private(set) var state = LoadState<UsageSummary>()
    // 관리자 키로 읽지 못한 이유다. 이때 값은 이 기기들의 기록이다.
    private(set) var failure: String?
    // 도표에서 색을 따로 받는 모델의 수다. 그보다 뒤의 모델은 한 색으로 모은다.
    static let seriesLimit = 6

    init(workspace: Workspace) { self.workspace = workspace }

    var revision: Int { workspace.claudeRevision }

    var periods: [(UsageSummary.Period, String)] {
        [
            (.thisMonth, String(localized: .usagePeriodThisMonth)), (.lastMonth, String(localized: .usagePeriodLastMonth)),
            (.last30, String(localized: .usagePeriodLast30)),
        ]
    }

    func load() async {
        let read = state.start()
        let found = await workspace.usage(period)
        if state.finish(.success(found.summary), of: read) { failure = found.failure }
    }

    func choose(_ period: UsageSummary.Period) {
        guard period != self.period else { return }
        self.period = period
        Task { await load() }
    }

    func retry() { Task { await load() } }

    // Anthropic의 날은 UTC로 나뉘고, 기록의 날은 이 기기의 달력으로 나뉜다.
    func calendar(_ s: UsageSummary) -> Calendar { s.unit == .cents ? Workspace.utc : workspace.calendar }

    func text(_ value: Double, _ s: UsageSummary) -> String {
        switch s.unit {
        case .cents: (value / 100).formatted(.currency(code: "USD"))
        case .tokens: Usage.text(Int(value))
        }
    }

    func source(_ s: UsageSummary) -> String {
        guard s.unit == .cents else { return String(localized: .usageSourceLocal) }
        guard let at = s.refreshedAt else { return String(localized: .usageSourceBilled) }
        let ago = RelativeDateTimeFormatter().localizedString(for: at, relativeTo: workspace.liveNow)
        return String(localized: .usageSourceBilledAt(ago))
    }

    func isEmpty(_ s: UsageSummary) -> Bool { s.total == 0 && s.requests == 0 && s.tasks.isEmpty }

    func stats(_ s: UsageSummary) -> [StatGroup.Item] {
        let (now, calendar) = (workspace.liveNow, calendar(s))
        var versus: String?
        if let before = s.previous, before > 0 || s.total > 0 {
            let gap = s.total - before
            versus =
                gap == 0
                ? String(localized: .usageVersusSame)
                : String(localized: gap > 0 ? .usageVersusUp(text(gap, s)) : .usageVersusDown(text(-gap, s)))
        }
        let title: LocalizedStringResource =
            s.unit == .tokens ? .usageStatTokens : s.organization == nil ? .usageStatSpentOrganization : .usageStatSpent
        var items = [StatGroup.Item(title: String(localized: title), value: text(s.total, s), detail: versus)]
        if let average = s.dailyAverage(now: now, calendar: calendar) {
            items.append(
                StatGroup.Item(
                    title: String(localized: .usageStatAverage), value: text(average, s),
                    detail: s.projection(now: now, calendar: calendar).map { String(localized: .usageStatProjection(text($0, s))) }))
        }
        if s.unit == .cents {
            items.append(
                StatGroup.Item(
                    title: String(localized: .usageStatTokens), value: Usage.text(s.tokens),
                    detail: String(localized: .usageStatRequests(s.requests))))
        } else {
            items.append(StatGroup.Item(title: String(localized: .usageStatRequestsTitle), value: s.requests.formatted()))
        }
        if let share = s.cacheReadShare {
            items.append(
                StatGroup.Item(
                    title: String(localized: .usageStatCache), value: share.formatted(.percent.precision(.fractionLength(0))),
                    detail: String(localized: .usageStatCacheDetail)))
        }
        return items
    }

    // 색을 따로 받는 모델의 ID다. 많이 쓴 차례다.
    func series(_ s: UsageSummary) -> [String] { s.models.prefix(Self.seriesLimit).map(\.id) }

    func name(_ model: String) -> String {
        model.isEmpty
            ? String(localized: .usageOtherModels) : workspace.claudeModels.first { $0.id == model }?.name ?? ModelName.display(model)
    }

    func bars(_ s: UsageSummary) -> [Bar] {
        let known = Set(series(s))
        return s.days.flatMap { day in
            var rest = 0.0
            var bars: [Bar] = []
            for part in day.parts {
                if known.contains(part.id) {
                    bars.append(
                        Bar(
                            id: "\(day.date.timeIntervalSince1970)-\(part.id)", day: day.date, series: name(part.id),
                            value: value(part.value, s), partial: day.partial))
                } else {
                    rest += part.value
                }
            }
            if rest > 0 {
                bars.append(
                    Bar(
                        id: "\(day.date.timeIntervalSince1970)-", day: day.date, series: String(localized: .usageOtherModels),
                        value: value(rest, s), partial: day.partial))
            }
            return bars
        }
    }

    // 도표의 세로 값이다. 금액은 달러로, 토큰은 그대로 둔다.
    func value(_ raw: Double, _ s: UsageSummary) -> Double { s.unit == .cents ? raw / 100 : raw }

    func average(_ s: UsageSummary) -> Double? {
        s.dailyAverage(now: workspace.liveNow, calendar: calendar(s)).map { value($0, s) }
    }

    func hasPartialDays(_ s: UsageSummary) -> Bool { s.days.contains(where: \.partial) }

    func axisText(_ value: Double, _ s: UsageSummary) -> String {
        s.unit == .cents ? value.formatted(.currency(code: "USD").precision(.fractionLength(0...2))) : Usage.text(Int(value))
    }

    func modelRows(_ s: UsageSummary) -> [Row] {
        let top = s.models.first?.value ?? 0
        let known = series(s)
        return s.models.map { part in
            let family = ModelName.family(part.id)
            return Row(
                id: part.id, name: name(part.id), logo: Workspace.modelLogos.contains(family) ? "logo-\(family)" : nil,
                share: top > 0 ? part.value / top : 0, value: text(part.value, s), series: known.firstIndex(of: part.id))
        }
    }

    static let taskLimit = 4

    func taskRows(_ s: UsageSummary) -> [Row] {
        let sorted = s.tasks.sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
        let top = Double(sorted.first?.value ?? 0)
        var rows = sorted.prefix(Self.taskLimit).map {
            Row(id: $0.key.rawValue, name: $0.key.label, share: top > 0 ? Double($0.value) / top : 0, value: Usage.text($0.value))
        }
        let rest = sorted.dropFirst(Self.taskLimit)
        if !rest.isEmpty {
            let sum = rest.reduce(0) { $0 + $1.value }
            rows.append(
                Row(
                    id: "", name: String(localized: .usageTasksMore(rest.count)), share: top > 0 ? Double(sum) / top : 0,
                    value: Usage.text(sum)))
        }
        return rows
    }

    // 입력, 캐시 쓰기, 캐시 읽기, 출력의 차례로 전체에서의 몫을 준다.
    func kindRows(_ s: UsageSummary) -> [Row] {
        let sum = s.kinds.values.reduce(0, +)
        guard sum > 0 else { return [] }
        return UsageSummary.TokenKind.allCases.enumerated().map { index, kind in
            let label: LocalizedStringResource =
                switch kind {
                case .input: .usageKindInput
                case .cacheWrite: .usageKindCacheWrite
                case .cacheRead: .usageKindCacheRead
                case .output: .usageKindOutput
                }
            let value = s.kinds[kind] ?? 0
            return Row(id: kind.rawValue, name: String(localized: label), share: value / sum, value: text(value, s), series: index)
        }
    }

    func kindsTitle(_ s: UsageSummary) -> String { String(localized: s.unit == .cents ? .usageKindsSpent : .usageKindsTokens) }

    // 조직 전체에서 Folio의 키가 쓴 몫이다. 키를 가려내지 못했으면 그렇다고 알린다.
    func organizationLine(_ s: UsageSummary) -> String? {
        guard s.unit == .cents else { return nil }
        guard let all = s.organization else { return String(localized: .usageOrganizationUnmatched) }
        guard all > 0 else { return nil }
        return String(localized: .usageOrganization(text(all, s), (s.total / all).formatted(.percent.precision(.fractionLength(0)))))
    }

    var failureLine: String? { failure.map { String(localized: .usageBilledFailed($0)) } }
}
