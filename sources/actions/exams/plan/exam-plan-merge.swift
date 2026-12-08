import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan merge", "한 정리 노트의 단계를 한 줄로 합치기",
    discussion:
        "첫 단계가 있는 날과 자리로 나머지 단계를 모은다. 합친 줄은 \"06 정독 및 증명\"처럼 단계를 함께 부른다. 진행은 단계마다 따로 센다. 다른 노트의 단계를 한 줄로 묶으려면 exam plan rename으로 같은 이름을 붙인다.",
    done: "{items}을(를) 한 줄로 합쳤습니다",
    examples: [#"folio exam plan merge EC4207/기말고사 "기말 01 Hall의 정리 정독" "기말 01 Hall의 정리 문제풀이""#],
    phrases: ["단계 합치기", "정독과 증명 같이", "한 줄로 합치기"], panel: true)
public struct ExamPlanMerge {
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 한 정리 노트의 단계 둘 이상. "<노트> <단계>"나 UUID다
    @Arg var items: [ExamPlanItem.ID]

    public func run(_ ctx: ActionContext) throws {
        let study = try ctx.study(course)
        let target = study.file.exams[try index(exam, in: study.file.exams, .valueExam)]
        let stages = try target.planItems(items)
        guard let first = stages.first, stages.count > 1, first.target.kind == .note,
            stages.allSatisfy({ $0.target.kind == .note && $0.target.id == first.target.id }),
            let order = study.planOrders(of: target)[first.id]
        else { throw ActionError.rule(String(localized: .errorPlanMergeOneNote)) }
        // 묶은 문제풀이는 묶음 줄에 서므로, 합치면 묶음의 한 항목만 다른 날로 가서 묶음 줄이 갈라진다.
        guard stages.allSatisfy({ study.joinedBooklet(of: $0) == nil }) else {
            throw ActionError.rule(String(localized: .errorPlanMergeJoined))
        }
        let day = study.shownDay(of: first)
        let leaving = stages.filter { study.shownDay(of: $0) != day }.map(\.id)
        if !leaving.isEmpty {
            guard Exam.planDays(today: study.today, examDay: try ctx.examDay(of: target)).contains(day) else {
                throw ActionError.rule(String(localized: .errorPlanMoveDay))
            }
        }
        try ctx.edit(course) { f in
            try f.update(\.exams, exam) { e in
                let before = e.plan
                e.movePlan(leaving, to: day)
                e.orderPlan(items, at: order)
                // 이름이 다르면 같은 자리여도 다른 줄이다.
                for i in e.plan.indices where items.contains(e.plan[i].id) { e.plan[i].rowTitle = first.rowTitle }
                if e.plan != before { e.touch(by: ctx.device, at: ctx.now) }
            }
        }
    }
}
