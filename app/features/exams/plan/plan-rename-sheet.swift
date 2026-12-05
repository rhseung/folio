import FolioDomain
import SwiftUI

struct PlanRenameSheet: View {
    @State private var model: PlanRenameModel
    @Environment(\.dismiss) private var dismiss

    init(model: PlanRenameModel) { _model = State(initialValue: model) }

    var body: some View {
        let choices = model.choices
        SheetForm(
            title: String(localized: .planRenameTitle), confirm: String(localized: .commonSave), isDisabled: !model.canSave,
            note: String(localized: .planRenameNote),
            carded: false, deleteTitle: model.isNamed ? String(localized: .planRenameClear) : nil,
            onDelete: unname
        ) {
            Card {
                FormRow(label: String(localized: .planRenameField), last: true) {
                    InlineField(model.placeholder, text: $model.title)
                }
            }
            if !choices.isEmpty {
                Block(String(localized: .planRenameWith)) {
                    Card {
                        ForEach(Array(choices.enumerated()), id: \.element.id) { i, choice in
                            PlanPickRow(title: choice.title, detail: choice.detail, isOn: choice.isOn, last: i == choices.count - 1) {
                                model.toggle(choice)
                            }
                        }
                    }
                }
            }
        } onConfirm: {
            if model.apply() { dismiss() }
        }
        .courseAccent(model.accent)
    }

    func unname() { if model.unname() { dismiss() } }
}
