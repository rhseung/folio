import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan place", "정리 노트의 단계를 공부 계획의 날에 직접 놓기",
    discussion:
        "앱이 놓은 단계와 별개로 한 번 더 놓는다. 같은 노트의 같은 단계가 이미 계획에 있으면 새 항목은 \"다시\"로 보이고, 카드나 채점으로 세지 않아 손으로 체크한다. 놓을 수 있는 날은 오늘부터 시험 전날까지다.",
    effect: .creates, done: "{note}의 단계를 {day}에 놓았습니다",
    examples: [#"folio exam plan place EC4207/기말고사 --note "기말 01 Hall의 정리" --stage proof --day 2026-12-05"#],
    phrases: ["단계 놓기", "증명 다시", "한 번 더", "여러 바퀴"], panel: true)
public struct ExamPlanPlace {
    @New var id: ExamPlanItem.ID
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 정리 노트
    var note: Note.ID
    /// 단계. read(정독), proof(증명), solve(문제풀이)
    var stage: PlanStage
    /// 날짜. 2026-12-03
    var day: LocalDate

    public func run(_ ctx: ActionContext) throws {
        let file = try ctx.file(course)
        let target = file.exams[try index(exam, in: file.exams, .valueExam)]
        guard file.notes.contains(where: { $0.id == note && $0.kind == .unit }) else {
            throw ActionError.rule(String(localized: .errorPlanPlaceNote))
        }
        guard Exam.planDays(today: try ctx.studyDay(), examDay: try ctx.examDay(of: target)).contains(day) else {
            throw ActionError.rule(String(localized: .errorPlanMoveDay))
        }
        try ctx.edit(course) { f in
            try f.update(\.exams, exam) { e in
                guard !e.plan.contains(where: { $0.id == id }) else {
                    throw ActionError.rule(String(localized: .errorIdTakenPlanItem("\(id)")))
                }
                e.plan.append(ExamPlanItem(id: id, day: day, target: .note(note, stage), edited: true))
                e.touch(by: ctx.device, at: ctx.now)
            }
        }
        ctx.made(id)
    }
}
