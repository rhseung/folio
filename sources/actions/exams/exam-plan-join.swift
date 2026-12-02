import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan join", "여러 정리 노트의 문제풀이 단계를 묶어 문제집 하나로 풀기",
    discussion:
        "묶은 단계는 계획에서 한 줄이 되고, 가장 늦은 단계의 날로 모인다. 문제집은 booklet make로 만들며 묶은 노트 모두의 범위에서 문제를 고르고 같은 문제는 한 번만 넣는다. 그 문제집의 채점이 끝나면 묶은 단계가 모두 끝난다. 묶기 전에 노트마다의 문제집으로 받은 채점도 센다. 이미 다른 묶음에 든 단계를 주면 그 묶음을 먼저 푼다.",
    done: "{items}을(를) 묶었습니다",
    examples: [#"folio exam plan join EC4207/기말고사 "기말 01 Hall의 정리 문제풀이" "기말 02 증가 경로 문제풀이""#],
    phrases: ["문제풀이 묶기", "문제집 합치기", "한 번에 풀기"], panel: true)
public struct ExamPlanJoin {
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 묶을 문제풀이 단계 둘 이상. "<노트> 문제풀이"나 UUID다
    @Arg var items: [ExamPlanItem.ID]

    public func run(_ ctx: ActionContext) throws {
        let file = try ctx.file(course)
        let target = file.exams[try index(exam, in: file.exams, .valueExam)]
        let chosen = try target.planItems(items)
        guard chosen.allSatisfy({ $0.target.kind == .note && $0.target.stage == .solve }) else {
            throw ActionError.rule(String(localized: .errorPlanJoinNotSolve))
        }
        // 묶음의 첫 노트가 이름과 주소를 정하므로, 준 차례가 아니라 정리 노트의 차례로 적는다.
        // 범위를 바꿔도 계획에 남은 노트가 있어서 범위 밖의 노트도 받는다.
        let picked = Set(chosen.compactMap(\.target.id))
        let notes = file.planOrder(of: target).filter(picked.contains)
        guard notes.count > 1 else { throw ActionError.rule(String(localized: .errorPlanJoinTooFew)) }
        guard file.bookletNotes(of: notes[0], kind: .solve) != notes else { return }
        let today = try ctx.studyDay()
        try ctx.edit(course) { f in
            f.joinBooklets(notes, kind: .solve, by: ctx.device, at: ctx.now)
            try f.update(\.exams, exam) { e in
                e.gatherPlan(items, today: today)
                e.touch(by: ctx.device, at: ctx.now)
            }
        }
    }
}
