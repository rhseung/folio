import FolioActions
import FolioCore
import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class PlanRenameModel: Identifiable {
    struct Choice: Identifiable {
        var id: String
        var title: String
        var detail: String
        var isOn: Bool
    }

    let workspace: Workspace
    private let row: PlanRow
    private var picked: Set<String> = []
    var title: String

    init(workspace: Workspace, row: PlanRow) {
        self.workspace = workspace
        self.row = row
        title = ""
        title = given ?? ""
    }

    private var exam: Exam? { workspace.course(row.courseId)?.file.exams.first { $0.id == row.examId } }

    // 지금 붙어 있는 이름이다. 이름이 없는 줄은 빈 칸으로 열고 지금 이름("08 문제풀이")을 자리표시로 보인다.
    private var given: String? { exam?.plan.first { $0.id == row.steps.first?.item }?.rowTitle }

    var placeholder: String { row.title }
    var isNamed: Bool { given != nil }
    var accent: CourseAccent { workspace.accent(row.courseId) }

    // 함께 묶을 수 있는 줄은 같은 시험, 같은 날의 다른 노트 줄이다. 다른 날의 단계는 같은 이름이어도 한 줄이 되지 않는다.
    private var others: [PlanRow] {
        guard let exam, let study = workspace.study(of: row.courseId) else { return [] }
        return study.planRows(of: exam).filter { other in
            other.id != row.id && other.day == row.day && other.kind.isNote && !other.kind.isJoined
        }
    }

    var choices: [Choice] {
        others.map { other in Choice(id: other.id, title: other.title, detail: other.topic ?? "", isOn: picked.contains(other.id)) }
    }

    func toggle(_ choice: Choice) { picked.formSymmetricDifference([choice.id]) }

    private func action(_ title: String) -> ExamPlanRename? {
        row.examId.map { exam in
            let items = row.steps.map(\.item) + others.filter { picked.contains($0.id) }.flatMap { $0.steps.map(\.item) }
            return ExamPlanRename(course: row.courseId, exam: exam, items: items, title: title)
        }
    }

    var canSave: Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || isNamed else { return false }
        return action(title).map(workspace.can) ?? false
    }

    func apply() -> Bool { action(title).map { workspace.run($0) != nil } ?? false }

    func unname() -> Bool { action("").map { workspace.run($0) != nil } ?? false }
}
