import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan detach", "정리 노트의 단계를 그 줄에서 떼어 따로 선 줄로 만들기",
    discussion: "뗀 단계는 같은 날 원래 줄의 바로 뒤에 선다. 여러 단계를 주면 그 단계들이 한 줄이 된다. 다른 날로 보내려면 exam plan move, 다시 합치려면 exam plan merge를 쓴다.",
    done: "{items}을(를) 따로 선 줄로 뗐습니다", examples: [#"folio exam plan detach EC4207/기말고사 "기말 01 Hall의 정리 문제풀이""#],
    phrases: ["단계 나누기", "단계 떼기", "문제풀이 따로"], panel: true)
public struct ExamPlanDetach {
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 정리 노트의 단계. "<노트> <단계>"나 UUID다
    @Arg var items: [ExamPlanItem.ID]

    public func run(_ ctx: ActionContext) throws {
        let study = try ctx.study(course)
        let target = study.file.exams[try index(exam, in: study.file.exams, .valueExam)]
        let stages = try target.planItems(items)
        guard let first = stages.first, stages.allSatisfy({ $0.target.kind == .note }),
            let slot = study.planSlot(beside: first.id, after: true, moving: items, in: target)
        else { throw ActionError.rule(String(localized: .errorPlanRenameNotNote)) }
        try ctx.edit(course) { f in
            try f.update(\.exams, exam) { e in
                e.orderPlan(items, at: slot.order)
                // 이름으로 묶인 줄에서도 빠져야 따로 선다.
                for i in e.plan.indices where items.contains(e.plan[i].id) { e.plan[i].rowTitle = nil }
                e.touch(by: ctx.device, at: ctx.now)
            }
        }
    }
}
