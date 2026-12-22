import FolioDomain
import SwiftUI

struct HistoryRow: View {
    let model: HistoryModel
    let row: HistoryModel.Row
    let last: Bool
    // 오늘 화면의 띠에서는 상세를 열지 않는다. 띠를 확인하면 행이 사라져 상세가 닫히기 때문이다.
    var opens = true
    @Environment(\.phoneShell) private var phone

    var body: some View {
        CardRow(last: last) {
            if opens {
                Button {
                    model.opened = row
                } label: {
                    label.contentShape(.rect)
                }
                .buttonStyle(.pointing(.plain))
                .popover(
                    isPresented: Binding(
                        get: { !phone && model.opened?.id == row.id }, set: { if !$0, model.opened?.id == row.id { model.opened = nil } }),
                    arrowEdge: .bottom
                ) {
                    HistoryDetail(model: model, row: row).padding(Theme.Space.l).frame(width: Theme.Size.popoverWide)
                }
            } else {
                label
            }
            if row.undone {
                Text(.historyUndone).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
            } else if model.refusal(row) == nil {
                Button(.historyUndo) { model.undo(row) }.buttonStyle(.pointing(.bordered)).fixedSize()
            }
        }
    }

    private var label: some View {
        HStack(spacing: Theme.Space.m) {
            if let course = row.course {
                CourseMark(model.workspace, course)
            } else {
                LineIcon(symbol: "clock.arrow.circlepath").foregroundStyle(Theme.Palette.textTertiary)
            }
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Text(row.title).font(Theme.Typeface.bodyStrong).lineLimit(phone ? 2 : 1)
                    if let score = row.score {
                        Text(score).monospacedDigit().foregroundStyle(Theme.Palette.textSecondary).lineLimit(1).fixedSize().sensitive()
                    }
                }
                Text(model.detail(row)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                if let refusal = model.refusal(row) {
                    Text(refusal).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .opacity(row.undone ? Theme.Opacity.disabled : 1)
            Spacer(minLength: 0)
        }
    }
}
