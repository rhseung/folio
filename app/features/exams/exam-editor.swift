import FolioActions
import FolioDomain
import SwiftUI

struct ExamEditor: View {
    @State private var model: ExamEditorModel
    @Environment(\.phoneShell) private var phone
    @Environment(\.dismiss) private var dismiss

    init(workspace: Workspace, course: LoadedCourse, exam: Exam) {
        _model = State(initialValue: ExamEditorModel(workspace: workspace, course: course, exam: exam))
    }

    var body: some View {
        let units = model.units
        let course = model.course
        SheetForm(title: model.title, confirm: model.confirm, isDisabled: model.disabled, note: model.note, carded: false, width: 560) {
            Block(String(localized: .examsEditorExam)) {
                Card {
                    FormRow(label: String(localized: .examsEditorName), last: course.file.components.isEmpty) {
                        InlineField(model.namePrompt, text: $model.draft.title)
                    }
                    if !course.file.components.isEmpty {
                        FormRow(label: String(localized: .examsEditorComponent), last: true) {
                            Select(selection: $model.draft.componentId, options: model.components)
                        }
                    }
                }
            }
            Block(String(localized: .examsEditorWhenWhere)) {
                Card {
                    if phone, model.draft.start != nil {
                        FormRow(label: String(localized: .examsEditorStart)) { start }
                        FormRow(label: String(localized: .examsEditorEnd), detail: timesNote, warns: true) { end }
                    } else {
                        FormRow(label: String(localized: .examsEditorWhen), detail: timesNote) {
                            if model.draft.start == nil {
                                Button(.examsEditorSetDate) { model.setDefaultStart() }
                                    .buttonStyle(.ghost)
                            } else {
                                HStack(spacing: Theme.Space.m) {
                                    start
                                    Text("–").foregroundStyle(Theme.Palette.textTertiary)
                                    end
                                }
                            }
                        }
                    }
                    FormRow(label: String(localized: .examsEditorLocation)) {
                        TextField(String(localized: .examsEditorLocationExample), text: $model.draft.location).pill(
                            width: Theme.Size.textField)
                    }
                    FormRow(label: String(localized: .examsEditorAllowed), last: model.isNew) {
                        InlineField(String(localized: .examsEditorAllowedExample), text: $model.draft.allowed)
                    }
                    if !model.isNew {
                        FormRow(
                            label: String(localized: .examsEditorSkipped), detail: String(localized: .examsEditorSkippedDetail), last: true
                        ) {
                            Switch(isOn: $model.skipped).accessibilityLabel(Text(.examsEditorSkipped))
                        }
                    }
                }
            }
            Block(String(localized: .examsScope)) {
                Card {
                    FormRow(label: String(localized: .examsEditorUnits)) {
                        MultiCombobox(
                            selection: $model.scope,
                            options: units.map { SelectOption(id: $0.unit.id, label: $0.unit.title, depth: $0.depth) },
                            prompt: String(localized: units.isEmpty ? .examsEditorNoUnits : .examsEditorPick),
                            subtree: { UnitTree.subtree(of: $0, in: course.file.units) }
                        )
                        .disabled(units.isEmpty)
                    }
                    FormRow(label: String(localized: .examsEditorScopeText), last: true) {
                        InlineField(String(localized: .examsEditorScopeTextExample), text: $model.draft.scopeText)
                    }
                }
            }
            TextArea(label: String(localized: .examsEditorMemo), text: $model.draft.memo)
        } onConfirm: {
            if model.apply() { dismiss() }
        }
    }

    private var timesNote: String? { model.endsBeforeStart ? String(localized: .examsEditorEndsBeforeStart) : nil }

    private var start: some View {
        DateChip(selection: Binding(get: { model.draft.start ?? .now }, set: model.setStart))
    }

    @ViewBuilder private var end: some View {
        if let end = model.endMinute {
            HStack(spacing: Theme.Space.m) {
                TimePicker(selection: Binding(get: { end }, set: model.setEnd))
                Button {
                    model.setEnd(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.pointing(.plain)).foregroundStyle(Theme.Palette.textTertiary)
                .help(Text(.examsEditorClearEnd)).accessibilityLabel(Text(.examsEditorClearEnd))
            }
        } else {
            Button(.examsEditorAddEnd) { model.addEnd() }.buttonStyle(.ghost)
        }
    }
}
