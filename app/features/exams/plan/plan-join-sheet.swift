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
                PlanPickRow(title: choice.title, detail: choice.detail, isOn: choice.isOn, last: i == choices.count - 1) {
                    model.toggle(choice)
                }
            }
        } onConfirm: {
            if model.join() { dismiss() }
        }
        .courseAccent(model.accent)
    }
}
