#if os(iOS)
import FolioDomain
import SwiftUI

struct PhoneQuickAdd: View {
    @State private var model: QuickAddModel
    @Environment(\.dismiss) private var dismiss

    init(workspace: Workspace, course: UUID?) {
        _model = State(initialValue: QuickAddModel(workspace: workspace, defaultCourse: course, showsEmptyChips: true))
    }

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            header
            QuickAddField(sheet: model) { dismiss() }
            rows
        }
        .padding(Theme.Space.l)
        .fittedSheet(overKeyboard: true)
    }

    private var header: some View {
        SheetHeader(title: String(localized: .rootQuickAdd)) {
            Button(.commonClose, systemImage: "xmark") { dismiss() }.buttonStyle(.glassCircle)
        } trailing: {
            Button(.commonAdd, systemImage: "arrow.up") { if model.submit() { dismiss() } }
                .buttonStyle(.glassCircleProminent)
                .disabled(!model.canSubmit)
        }
    }

    private var rows: some View {
        let read = model.read
        return Card {
            row(.quickAddChipCourse, .course(read.courseId))
            row(.searchKindAssignment, .folder(read.folderName))
            row(.quickAddChipDue, .due(read.due), last: read.repeats == nil)
            if let repeats = read.repeats { row(.quickAddChipRepeat, .repeats(repeats), last: true) }
        }
    }

    private func row(_ title: LocalizedStringResource, _ chip: QuickAddModel.Chip, last: Bool = false) -> some View {
        FormRow(label: String(localized: title), last: last) {
            QuickAddChip(model: model, chip: chip, row: true)
        }
    }
}
#endif
