import Charts
import FolioAI
import FolioDomain
import SwiftUI

// 모델 탭의 사용량 영역이다. 관리자 키가 있으면 금액으로, 없으면 토큰으로 같은 모양을 그린다.
struct UsagePanel: View {
    @State private var model: UsageModel

    init(workspace: Workspace) { _model = State(initialValue: UsageModel(workspace: workspace)) }

    var body: some View {
        Block(
            title: String(localized: .settingsUsage),
            trailing: {
                SegmentedControl(
                    selection: Binding(get: { model.period }, set: { model.choose($0) }), options: model.periods, size: .small)
            },
            content: {
                AsyncContent(
                    state: model.state, retry: model.retry, content: { content($0) },
                    placeholder: { SkeletonRows(count: 4, leading: false) })
            }
        )
        // 관리자 키를 넣거나 지우면 출처가 바뀌므로 다시 읽는다.
        .task(id: model.revision) { await model.load() }
    }

    func content(_ s: UsageSummary) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                Badge(model.source(s))
                if let failure = model.failureLine {
                    Text(failure).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.warning).lineLimit(2)
                }
            }
            if model.isEmpty(s) {
                Card { CardRow(last: true) { EmptyLine(String(localized: .settingsNoRequests)) } }
            } else {
                StatGroup(items: model.stats(s))
                if !s.days.isEmpty { Card(padding: Theme.Space.xl) { chart(s) } }
                Fold(wideFrom: 520, spacing: Theme.Space.m, stackSpacing: Theme.Space.m) {
                    if !s.models.isEmpty { list(String(localized: .usageModels), model.modelRows(s)) }
                    if !s.tasks.isEmpty { list(String(localized: .usageTasks), model.taskRows(s)) }
                }
                kinds(s)
            }
        }
    }

    // 하루가 막대 하나이고 모델마다 색을 쌓는다. 점선은 하루 평균이다.
    func chart(_ s: UsageSummary) -> some View {
        let series = model.series(s).map(model.name) + [String(localized: .usageOtherModels)]
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Chart {
                ForEach(model.bars(s)) { bar in
                    BarMark(
                        x: .value(String(localized: .usageAxisDay), bar.day, unit: .day, calendar: model.calendar(s)),
                        y: .value(String(localized: .usageAxisValue), bar.value)
                    )
                    .foregroundStyle(by: .value(String(localized: .usageAxisModel), bar.series))
                    .opacity(bar.partial ? Theme.Opacity.faded : 1)
                }
                if let average = model.average(s) {
                    RuleMark(y: .value(String(localized: .usageStatAverage), average))
                        .lineStyle(StrokeStyle(lineWidth: Theme.Size.line, dash: [Theme.Space.xs, Theme.Space.xs]))
                        .foregroundStyle(Theme.Palette.textTertiary)
                }
            }
            .chartXScale(domain: s.start...s.end)
            .chartForegroundStyleScale(domain: series, range: series.indices.map(Self.color))
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 7, calendar: model.calendar(s))) { _ in
                    AxisValueLabel(format: .dateTime.month(.defaultDigits).day()).foregroundStyle(Theme.Palette.textTertiary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Theme.Palette.lineSoft)
                    AxisValueLabel {
                        if let v = value.as(Double.self) { Text(model.axisText(v, s)).foregroundStyle(Theme.Palette.textTertiary) }
                    }
                }
            }
            .chartLegend(.hidden)
            .font(Theme.Typeface.caption)
            .frame(height: Theme.Size.chartCompact)
            .accessibilityLabel(Text(.settingsUsage))
            if model.hasPartialDays(s) {
                Text(.usageChartPartial).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
            }
        }
    }

    func list(_ title: String, _ rows: [UsageModel.Row]) -> some View {
        Card(padding: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Caption(title)
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        HStack(spacing: Theme.Space.s) {
                            if let logo = row.logo {
                                Image(decorative: logo).resizable().scaledToFit().frame(width: Theme.Size.logo, height: Theme.Size.logo)
                            }
                            Text(row.name).lineLimit(1)
                            Spacer(minLength: Theme.Space.s)
                            Text(row.value).monospacedDigit().foregroundStyle(Theme.Palette.textSecondary)
                        }
                        bar(row.share, color: row.series.map(Self.color) ?? Theme.Palette.textTertiary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .font(Theme.Typeface.body)
    }

    func bar(_ share: Double, color: Color) -> some View {
        Capsule().fill(Theme.Palette.fill).frame(height: Theme.Size.track)
            .overlay(alignment: .leading) {
                GeometryReader { room in Capsule().fill(color).frame(width: room.size.width * min(1, max(0, share))) }
            }
            .accessibilityHidden(true)
    }

    // 금액이나 토큰이 입력, 캐시 쓰기, 캐시 읽기, 출력 가운데 어디로 나갔는지다.
    @ViewBuilder func kinds(_ s: UsageSummary) -> some View {
        let rows = model.kindRows(s)
        if !rows.isEmpty || model.organizationLine(s) != nil {
            Card(padding: Theme.Space.l) {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    if !rows.isEmpty {
                        Caption(model.kindsTitle(s))
                        GeometryReader { room in
                            HStack(spacing: Theme.Space.xxs) {
                                ForEach(rows) { row in
                                    Self.kindColor(row.series ?? 0).frame(width: max(0, room.size.width * row.share - Theme.Space.xxs))
                                }
                            }
                        }
                        .frame(height: Theme.Size.track)
                        .clipShape(.capsule)
                        .accessibilityHidden(true)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Theme.Space.l) { legend(rows) }
                            VStack(alignment: .leading, spacing: Theme.Space.xs) { legend(rows) }
                        }
                    }
                    if let line = model.organizationLine(s) {
                        Text(line).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
            }
            .font(Theme.Typeface.body)
        }
    }

    func legend(_ rows: [UsageModel.Row]) -> some View {
        ForEach(rows) { row in
            HStack(spacing: Theme.Space.xs) {
                Circle().fill(Self.kindColor(row.series ?? 0)).frame(width: Theme.Space.s, height: Theme.Space.s).accessibilityHidden(true)
                Text(row.name).foregroundStyle(Theme.Palette.textSecondary)
                Text(row.value).monospacedDigit()
            }
            .font(Theme.Typeface.caption)
            .lineLimit(1)
            .accessibilityElement(children: .combine)
        }
    }

    // 모델의 차례대로 과목 색 프리셋을 돌려 쓴다. 색을 따로 받지 못한 모델은 무채색이다.
    static func color(_ index: Int) -> Color {
        index < UsageModel.seriesLimit ? CourseAccent.presets[index % CourseAccent.presets.count].accent.color : Theme.Palette.textTertiary
    }

    // 입력과 캐시 쓰기는 무채색의 짙고 옅은 두 단계, 캐시 읽기는 아낀 몫이라 초록, 출력은 강조색이다.
    static func kindColor(_ index: Int) -> Color {
        [Theme.Palette.textSecondary, Theme.Palette.lineStrong, Theme.Palette.success, Theme.Palette.info][index % 4]
    }
}
