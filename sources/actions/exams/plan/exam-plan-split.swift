import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan split", "묶은 문제풀이를 노트마다의 단계로 되돌리기",
    discussion: "묶기 전 노트마다의 문제집으로 돌아간다. 묶어서 만든 PDF는 Study에 남는다. 날짜는 묶을 때 모은 날에 남는다.",
    done: "{item}의 묶음을 풀었습니다", examples: [#"folio exam plan split EC4207/기말고사 "기말 03 트리 문제풀이""#],
    phrases: ["묶음 풀기", "문제풀이 나누기"], panel: true)
public struct ExamPlanSplit {
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 묶음에 든 문제풀이 단계 하나
    @Arg var item: ExamPlanItem.ID

    public func run(_ ctx: ActionContext) throws {
        let file = try ctx.file(course)
        let target = file.exams[try index(exam, in: file.exams, .valueExam)]
        guard let note = try target.planItems([item]).first?.target.id, file.joinedBooklet(of: note, kind: .solve) != nil else {
            throw ActionError.rule(String(localized: .errorPlanSplitNotJoined))
        }
        try ctx.edit(course) { f in f.splitBooklets(of: note, kind: .solve, by: ctx.device, at: ctx.now) }
    }
}
