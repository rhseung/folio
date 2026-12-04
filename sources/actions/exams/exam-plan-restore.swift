import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan restore", "공부 계획에서 뺀 항목을 되살리기. 날을 주면 그 날로 옮긴다", done: "{items}을(를) 공부 계획에 되살렸습니다",
    phrases: ["계획 되살리", "뺀 항목 되돌리"], cli: .manual(reason: "뺀 항목은 계획 항목 찾기에 보이지 않아 뺀 항목 가운데서 찾는다"),
    panel: true)
public struct ExamPlanRestore {
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 뺀 항목의 이름이나 UUID. 정리 노트의 단계는 "<노트> <단계>"다
    @Arg var items: [ExamPlanItem.ID]
    /// 되살린 항목을 놓을 날. 없으면 뺄 때의 날이다. 2026-12-03
    var day: LocalDate?

    public func run(_ ctx: ActionContext) throws {
        let file = try ctx.file(course)
        if let day {
            let examDay = try ctx.examDay(of: file.exams[try index(exam, in: file.exams, .valueExam)])
            guard Exam.planDays(today: try ctx.studyDay(), examDay: examDay).contains(day) else {
                throw ActionError.rule(String(localized: .errorPlanMoveDay))
            }
        }
        try ctx.edit(course) { f in
            try f.update(\.exams, exam) { e in
                _ = try e.removedPlanItems(items)
                e.restorePlan(items, to: day)
                e.touch(by: ctx.device, at: ctx.now)
            }
        }
    }
}
