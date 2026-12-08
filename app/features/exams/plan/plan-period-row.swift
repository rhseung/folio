import FolioDomain
import SwiftUI

// 시험 하나의 공부 기간이다. 처음 놓을 때만 이 기간에 정리 노트를 고르게 펴고, 그 뒤로는 기간을 바꿔도 놓인 줄을 옮기지 않는다.
struct PlanPeriodRow: View {
    let model: PlanModel
    let period: PlanModel.Period
    var last = false

    @Environment(\.phoneShell) private var phone

    var body: some View {
        if phone { fields } else { line }
    }

    @ViewBuilder private var fields: some View {
        CardRow {
            if model.showsCourse { CourseMark(model.workspace, period.courseId) }
            RowTitle(title: period.title, detail: period.detail)
        }
        FormRow(label: String(localized: .planPeriodStart)) { start }
        FormRow(label: String(localized: .planPeriodEnd)) { end }
        FormRow(label: String(localized: .planPeriodAfter), last: last) { after }
    }

    private var start: some View {
        DateChip(selection: Binding(get: { period.start }, set: { model.setStart($0, of: period) }), showsTime: false, showsYear: false)
            .fixedSize()
    }

    private var end: some View {
        DateChip(selection: Binding(get: { period.end }, set: { model.setEnd($0, of: period) }), showsTime: false, showsYear: false)
            .fixedSize()
    }

    private var after: some View {
        SegmentedControl(
            selection: Binding(get: { period.period.after }, set: { model.setAfter($0, of: period) }),
            options: model.afterOptions, size: .small
        )
        .fixedSize()
        .help(Text(.planAfterHelp))
    }

    private var line: some View {
        CardRow(last: last) {
            if model.showsCourse { CourseMark(model.workspace, period.courseId) }
            FoldingRow {
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(period.title).lineLimit(1)
                    if let detail = period.detail {
                        Text(detail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textSecondary).lineLimit(1)
                    }
                }
            } control: {
                // 좁은 칸에서는 기간 뒤 고르기가 날짜 아래로 내려간다. 날짜 둘은 한 쌍이라 함께 둔다.
                FlowLayout(spacing: Theme.Space.m, centered: true) {
                    HStack(spacing: Theme.Space.s) {
                        start
                        Text(verbatim: "–").foregroundStyle(Theme.Palette.textTertiary)
                        end
                    }
                    after
                }
                .layoutPriority(1)
            }
        }
    }
}
