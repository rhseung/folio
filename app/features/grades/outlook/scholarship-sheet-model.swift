import FolioActions
import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class ScholarshipSheetModel: Identifiable {
    let workspace: Workspace
    let original: Scholarship?
    var name: String
    var usesGPA: Bool
    var minGPA: Double
    var usesPercentile: Bool
    var minPercentile: Double
    var minCredits: Double
    var limitsFailures: Bool
    var maxFailures: Int
    var pending: PendingAction?

    init(workspace: Workspace, scholarship: Scholarship?) {
        self.workspace = workspace
        original = scholarship
        name = scholarship?.name ?? ""
        usesGPA = scholarship?.minGPA != nil
        minGPA = scholarship?.minGPA ?? 3.5
        usesPercentile = scholarship?.minPercentile != nil
        minPercentile = scholarship?.minPercentile ?? 87
        minCredits = scholarship?.minCredits ?? 12
        limitsFailures = scholarship?.maxFailures != nil
        maxFailures = scholarship?.maxFailures ?? 2
    }

    var title: String { String(localized: original == nil ? .gradesScholarshipAdd : .commonEditNamed(original?.name ?? "")) }
    var confirm: String { String(localized: original == nil ? .commonAdd : .commonSave) }
    var maxPoints: Double { workspace.catalog.maxPoints }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    private var action: any Action {
        let gpa = usesGPA ? minGPA : nil
        let percentile = usesPercentile ? minPercentile : nil
        let failures = limitsFailures ? maxFailures : nil
        guard let original else {
            return ScholarshipAdd(name: trimmed, minGPA: gpa, minPercentile: percentile, minCredits: minCredits, maxFailures: failures)
        }
        return ScholarshipSet(
            name: original.name, rename: .changed(original.name, trimmed), minGPA: .set(gpa), minPercentile: .set(percentile),
            minCredits: .set(minCredits), maxFailures: .set(failures))
    }

    var note: String? { trimmed.isEmpty ? nil : workspace.refusal(action) }
    var disabled: Bool { trimmed.isEmpty || note != nil }

    func apply() -> Bool { workspace.run(action) != nil }

    func remove(then done: @escaping @MainActor () -> Void) {
        guard let original else { return }
        pending = workspace.ask(ScholarshipRemove(name: original.name)) { _ in done() }
    }
}
