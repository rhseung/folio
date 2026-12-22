import FolioActions
import FolioDomain
import SwiftUI

struct HistoryDetail: View {
    let model: HistoryModel
    let row: HistoryModel.Row
    @Environment(\.openLink) private var openLink

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text(row.title).font(Theme.Typeface.sectionTitle).fixedSize(horizontal: false, vertical: true)
            let values = model.values(row)
            if !values.isEmpty {
                Card {
                    ForEach(values, id: \.self) { value in
                        CardRow(last: value == values.last) {
                            Text(value.label).foregroundStyle(Theme.Palette.textSecondary)
                            Spacer(minLength: Theme.Space.s)
                            change(value).sensitive(value.isGrade ? .inline : nil)
                        }
                    }
                }
            }
            Card {
                if let course = model.courseName(row) { fact(.historyCourse, course) }
                fact(.historyPlace, row.entry.event.place)
                fact(.historyTime, model.when(row), last: true)
            }
            if let refusal = model.refusal(row) {
                Text(refusal).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Theme.Space.s) {
                Spacer(minLength: 0)
                if let target = model.target(row) {
                    Button(target.title) {
                        model.opened = nil
                        openLink(target.link)
                    }
                    .buttonStyle(.ghost).lineLimit(1)
                }
                if !row.undone {
                    Button(.historyUndo) { model.undo(row) }.buttonStyle(.prominent).disabled(model.refusal(row) != nil)
                }
            }
        }
    }

    private func fact(_ title: LocalizedStringResource, _ value: String, last: Bool = false) -> some View {
        CardRow(last: last) {
            Text(title).foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: Theme.Space.s)
            Text(value).lineLimit(1)
        }
    }

    private func change(_ value: HistoryValue) -> some View {
        VStack(alignment: .trailing, spacing: Theme.Space.xxs) {
            HStack(spacing: Theme.Space.xs) {
                if let before = value.before {
                    Text(before).strikethrough().foregroundStyle(Theme.Palette.textTertiary)
                }
                if let after = value.after { Text(after) }
            }
            if let now = value.now {
                Text(.historyNow(now)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.warning)
            }
        }
        .multilineTextAlignment(.trailing).lineLimit(3)
    }
}
