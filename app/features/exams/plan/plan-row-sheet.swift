import FolioDomain
import SwiftUI

struct PlanRowSheet: View {
    let model: PlanModel
    let row: PlanRow
    let open: (PlanStage?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            SheetHeader(title: row.title) {
                Button(.commonClose, systemImage: "xmark") { dismiss() }.buttonStyle(.glassCircle)
            } trailing: {
                EmptyView()
            }
            if model.destination(row, stage: nil) != nil {
                Card {
                    CardRow(last: true) {
                        LineIcon(symbol: "doc.text").foregroundStyle(accent.ink).frame(width: Theme.Space.xl)
                        RowTitle(title: String(localized: .commonOpen), detail: model.detail(row).nilIfEmpty)
                        Spacer(minLength: Theme.Space.s)
                        RowChevron()
                    }
                    .opens { leave(nil) }
                }
            }
            let steps = model.steps(row)
            if !steps.isEmpty {
                Block(String(localized: .planSteps)) {
                    Card { ForEach(steps) { step in line(step, last: step.id == steps.last?.id) } }
                }
            }
            ItemMenuCard(
                source: PlanRowMenuSource(model: model, row: row),
                hides: { if case .done = $0 { true } else { false } },
                close: { dismiss() })
        }
        .padding(Theme.Space.l)
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.text)
        .fittedSheet()
    }

    func line(_ step: PlanRow.Step, last: Bool) -> some View {
        let opens = model.destination(row, stage: step.stage) != nil
        return CardRow(last: last) {
            Checkbox(isOn: step.isDone) { model.toggle(step, in: row) }
                .frame(width: Theme.Space.xl)
                .accessibilityLabel(model.label(step, in: row))
            Text(model.chip(step, in: row)).monospacedDigit()
            Spacer(minLength: Theme.Space.s)
            if opens { RowChevron() }
        }
        .opens { if opens { leave(step.stage) } else { model.toggle(step, in: row) } }
    }

    func leave(_ stage: PlanStage?) {
        dismiss()
        open(stage)
    }
}
