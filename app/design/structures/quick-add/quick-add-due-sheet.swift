import FolioDomain
import SwiftUI

struct QuickAddDueSheet: View {
    let model: QuickAddModel
    let date: Date?
    @Binding var repeats: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            SheetHeader(title: String(localized: .quickAddChipDue)) {
                if date != nil {
                    Button(.quickAddClearDue, systemImage: "trash", role: .destructive) {
                        model.pickDue(nil)
                        dismiss()
                    }
                    .buttonStyle(.glassCircle)
                }
            } trailing: {
                Button(.commonDone, systemImage: "checkmark") { dismiss() }.buttonStyle(.glassCircleProminent)
            }
            Card(padding: Theme.Space.l) {
                DatePanel(date: Binding(get: { date ?? model.newDue }, set: { model.pickDue($0) }))
            }
            Card {
                FormRow(label: String(localized: .quickAddRepeatToggle), last: true) {
                    Toggle(String(localized: .quickAddRepeatToggle), isOn: $repeats).labelsHidden()
                }
            }
        }
        .padding(Theme.Space.l)
        .fittedSheet()
    }
}
