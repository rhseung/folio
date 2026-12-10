import FolioActions
import FolioDomain
import FolioStorage
import SwiftUI

struct EditCourseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: EditCourseModel

    init(workspace: Workspace, course: LoadedCourse) {
        _model = State(initialValue: EditCourseModel(workspace: workspace, course: course))
    }

    var body: some View {
        let course = model.course
        SheetForm(
            title: String(localized: .courseEdit), confirm: String(localized: .commonSave), isDisabled: !model.canSave,
            note: model.note, carded: false, width: 600
        ) {
            Block(String(localized: .courseEditCourse)) {
                Card {
                    FormRow(label: String(localized: .courseEditName)) {
                        InlineField(String(localized: .courseEditNameExample), text: $model.title)
                    }
                    FormRow(label: String(localized: .courseEditCode), detail: model.codeDetail) {
                        CodesMenu(codes: $model.codes)
                        TextField("2004-02", text: $model.number).pill(width: Theme.Size.codeField)
                    }
                    if model.codes.count > 1 {
                        FormRow(label: String(localized: .courseEditMainCode)) {
                            Select(selection: Binding(get: { model.codes[0] }, set: model.makeMain), options: model.codeOptions)
                        }
                    }
                    FormRow(label: String(localized: .courseEditCredits)) { CreditsField(credits: $model.credits) }
                    FormRow(label: String(localized: .courseEditGrading), last: true) {
                        Select(selection: $model.mode, options: [GradingMode.relative, .absolute, .passFail].map { ($0, $0.label) })
                    }
                }
            }
            ClassTimesBlock(schedule: $model.schedule, newTime: model.workspace.settings.newClassTime)
            Block(String(localized: .courseEditRetake)) {
                Card {
                    if model.showsRetakeOf {
                        FormRow(label: String(localized: .courseEditRetakeOf), detail: String(localized: .courseEditRetakeOfDetail)) {
                            Select(selection: $model.retakeOf, options: model.retakeOptions)
                        }
                    }
                    FormRow(
                        label: String(localized: .courseEditRetakePlan), detail: String(localized: .courseEditRetakePlanDetail),
                        last: !model.plansRetake
                    ) {
                        Switch(isOn: $model.plansRetake).accessibilityLabel(Text(.courseEditRetakePlan))
                    }
                    if model.plansRetake {
                        FormRow(label: String(localized: .courseEditRetakeTerm)) {
                            NumberField(value: $model.retakeYear, in: 2000...2100, width: 88)
                            Select(selection: $model.retakeTerm, options: model.retakeTerms)
                        }
                        FormRow(
                            label: String(localized: .courseEditRetakeCode), detail: String(localized: .courseEditRetakeCodeDetail),
                            last: true
                        ) {
                            TextField("MM4402", text: $model.retakeCode).pill(width: Theme.Size.codeField)  // strings: data, 과목 코드의 예시
                        }
                    }
                }
            }
            Block(String(localized: .courseEditManage)) {
                Card {
                    FormRow(label: String(localized: .courseInfoPeople)) {
                        MultiCombobox(selection: $model.people, options: model.peopleOptions, prompt: model.peoplePlaceholder)
                    }
                    FormRow(label: String(localized: .courseEditCategories), detail: String(localized: .courseEditCategoriesDetail)) {
                        CategoryMenu(selection: $model.categories, course: model.draft)
                    }
                    if model.showsSharing {
                        FormRow(label: String(localized: .courseEditSharing), detail: String(localized: .courseEditSharingDetail)) {
                            Switch(isOn: $model.sharingApproved)
                        }
                    }
                    FormRow(label: String(localized: .courseEditReviews), detail: String(localized: .courseEditReviewsDetail)) {
                        Switch(isOn: $model.reviews)
                    }
                    FormRow(label: String(localized: .courseEditIcon), detail: String(localized: .courseEditIconDetail)) {
                        CourseIconPicker(icon: $model.icon, color: model.workspace.accent(course.id, token: model.color).color)
                    }
                    FormRow(label: String(localized: .courseEditColor), last: true) {
                        HStack(spacing: Theme.Space.s) {
                            if model.color.isEmpty {
                                Text(.courseEditColorAuto).foregroundStyle(Theme.Palette.textTertiary)
                            } else {
                                Button(.courseEditColorMakeAuto) { model.color = "" }.buttonStyle(.ghost)
                            }
                            CourseColorSwatches(token: $model.color)
                        }
                    }
                }
            }
        } onConfirm: {
            if model.confirm() { dismiss() }
        }
    }
}
