import FolioDomain
import SwiftUI

struct HistoryView: View {
    @State private var model: HistoryModel
    @Environment(\.phoneShell) private var phone

    init(workspace: Workspace) { _model = State(initialValue: HistoryModel(workspace: workspace)) }

    var body: some View {
        let days = model.days
        Page(maxWidth: 760) {
            PageHeader(title: String(localized: .historyTitle), subtitle: model.subtitle)
            if days.isEmpty {
                EmptyCard(
                    systemImage: "clock.arrow.circlepath", title: String(localized: .historyEmpty),
                    detail: String(localized: .historyEmptyDetail))
            }
            ForEach(days) { day in
                Block(day.title) {
                    Card {
                        ForEach(day.rows) { row in HistoryRow(model: model, row: row, last: row.id == day.rows.last?.id) }
                    }
                }
            }
        }
        .task(id: model.revision) { model.check() }
        .confirming($model.pending)
        .sheet(item: Binding(get: { phone ? model.opened : nil }, set: { model.opened = $0 })) { row in
            HistoryDetail(model: model, row: row).padding(Theme.Space.l).fittedSheet()
        }
    }
}
