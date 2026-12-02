import FolioDomain
import SwiftUI

struct PlanJoinSheet: View {
    @State private var model: PlanJoinModel
    @Environment(\.dismiss) private var dismiss

    init(model: PlanJoinModel) { _model = State(initialValue: model) }

    var body: some View {
        let choices = model.choices
        SheetForm(title: String(localized: .planJoinTitle), confirm: String(localized: .planJoinConfirm), isDisabled: !model.canJoin) {
            ForEach(Array(choices.enumerated()), id: \.element.id) { i, choice in
                PlanJoinRow(choice: choice, last: i == choices.count - 1) { model.toggle(choice) }
            }
        } onConfirm: {
            if model.join() { dismiss() }
        }
        .courseAccent(model.accent)
    }
}

private struct PlanJoinRow: View {
    let choice: PlanJoinModel.Choice
    let last: Bool
    let toggle: () -> Void
    @Environment(\.accent) private var accent

    var body: some View {
        Button(action: toggle) {
            CardRow(last: last) {
                LineIcon(symbol: choice.isOn ? "checkmark.circle" : "circle", filled: choice.isOn)
                    .foregroundStyle(choice.isOn ? accent.color : Theme.Palette.textTertiary).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(choice.title).lineLimit(1)
                    Text(choice.detail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .accessibilityAddTraits(choice.isOn ? .isSelected : [])
    }
}
