import FolioActions
import FolioCore
import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class PlanJoinModel: Identifiable {
    struct Choice: Identifiable {
        var id: UUID
        var title: String
        var detail: String
        var isOn: Bool
    }

    let workspace: Workspace
    private let row: PlanRow
    private var picked: Set<UUID>

    init(workspace: Workspace, row: PlanRow) {
        self.workspace = workspace
        self.row = row
        picked = []
        let items = items
        // 묶음을 고칠 때는 지금 묶인 것에서, 새로 묶을 때는 정독을 끝낸 노트의 문제풀이에서 시작한다.
        let start = row.kind.isJoined ? [] : items.filter(hasRead)
        picked = Set(start.map(\.id)).union(row.steps.map(\.item)).intersection(items.map(\.id))
    }

    private var exam: Exam? { workspace.course(row.courseId)?.file.exams.first { $0.id == row.examId } }
    private var study: CourseStudy? { workspace.study(of: row.courseId) }
    private var items: [ExamPlanItem] { exam.flatMap { study?.joinable(row, in: $0) } ?? [] }

    private func hasRead(_ item: ExamPlanItem) -> Bool {
        guard let exam, let study, let note = item.target.id else { return false }
        return exam.plan.contains { !$0.isRemoved && $0.target == .note(note, .read) && study.isDone($0) }
    }

    var accent: CourseAccent { workspace.accent(row.courseId) }

    var choices: [Choice] {
        items.map { item in
            let title = study?.file.notes.first { $0.id == item.target.id }?.title ?? ""
            let day = item.day.date(in: workspace.calendar).map { CourseFile.day($0, calendar: workspace.calendar) } ?? ""
            return Choice(
                id: item.id, title: title, detail: hasRead(item) ? String(localized: .planJoinRead(day)) : day,
                isOn: picked.contains(item.id))
        }
    }

    func toggle(_ choice: Choice) { picked.formSymmetricDifference([choice.id]) }

    private var action: ExamPlanJoin? {
        row.examId.map { exam in
            ExamPlanJoin(course: row.courseId, exam: exam, items: items.map(\.id).filter(picked.contains))
        }
    }

    var canJoin: Bool { picked.count > 1 && action.map(workspace.can) == true }

    func join() -> Bool { action.map { workspace.run($0) != nil } ?? false }
}
