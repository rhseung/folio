import FolioDomain
import SwiftUI

struct ScholarshipSheet: View {
    @Bindable var model: ScholarshipSheetModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetForm(
            title: model.title, confirm: model.confirm, isDisabled: model.disabled, note: model.note,
            deleteTitle: model.original == nil ? nil : String(localized: .gradesScholarshipRemove),
            onDelete: { model.remove { dismiss() } },
            rows: {
                FormRow(label: String(localized: .gradesScholarshipName)) {
                    InlineField(String(localized: .gradesScholarshipNameExample), text: $model.name)
                }
                FormRow(label: String(localized: .gradesScholarshipMinGpa), detail: String(localized: .gradesScholarshipEitherDetail)) {
                    if model.usesGPA {
                        NumberField(value: $model.minGPA, in: 0...model.maxPoints, step: 0.1, fractionLength: 2, width: 88)
                    }
                    Switch(isOn: $model.usesGPA).accessibilityLabel(Text(.gradesScholarshipMinGpa))
                }
                FormRow(label: String(localized: .gradesScholarshipMinPercentile)) {
                    if model.usesPercentile {
                        NumberField(value: $model.minPercentile, in: 0...100, step: 1, fractionLength: 1, width: 88)
                    }
                    Switch(isOn: $model.usesPercentile).accessibilityLabel(Text(.gradesScholarshipMinPercentile))
                }
                FormRow(
                    label: String(localized: .gradesScholarshipMinCredits), detail: String(localized: .gradesScholarshipMinCreditsDetail)
                ) {
                    NumberField(value: $model.minCredits, in: 0...30, step: 1, width: 88)
                }
                FormRow(
                    label: String(localized: .gradesScholarshipMaxFailures), detail: String(localized: .gradesScholarshipMaxFailuresDetail),
                    last: true
                ) {
                    if model.limitsFailures { NumberField(value: $model.maxFailures, in: 1...10, width: 64) }
                    Switch(isOn: $model.limitsFailures).accessibilityLabel(Text(.gradesScholarshipMaxFailures))
                }
            },
            onConfirm: { if model.apply() { dismiss() } }
        )
        .confirming($model.pending)
    }
}
