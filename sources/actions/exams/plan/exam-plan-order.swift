import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan order", "공부 계획 항목을 다른 항목의 바로 앞이나 뒤로 옮겨 하루 안의 차례 정하기",
    discussion:
        "하루의 줄은 과목을 넘어 한 차례로 서고, 위에 선 줄이 먼저 할 일이다. 기준 항목이 다른 날에 있으면 그 날로 옮긴다. 옮길 수 있는 날은 오늘부터 시험 전날까지다. 여러 항목을 주면 같은 자리에 놓여, 한 노트의 단계는 한 줄이 된다. 차례를 정한 항목은 다시 놓아도 그 자리에 남는다.",
    done: "{items}의 차례를 바꿨습니다",
    examples: [#"folio exam plan order EC4207/기말고사 "기말 01 Hall의 정리 문제풀이" --before "기말 01 Hall의 정리 정독""#],
    phrases: ["계획 순서", "차례 바꾸기", "먼저 하기", "뒤에 하기"], panel: true)
public struct ExamPlanOrder {
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 항목 이름이나 UUID. 정리 노트의 단계는 "<노트> <단계>"다
    @Arg var items: [ExamPlanItem.ID]
    /// 이 항목의 바로 뒤에 놓는다
    var after: ExamPlanItem.ID?
    /// 이 항목의 바로 앞에 놓는다
    var before: ExamPlanItem.ID?
    /// 화면이 이웃한 두 줄 사이로 정한 자리. 과목을 넘는 이웃은 화면만 안다
    @Hidden var position: Double?
    /// 자리와 함께 주는 날
    @Hidden var day: LocalDate?

    public func run(_ ctx: ActionContext) throws {
        let study = try ctx.study(course)
        let target = study.file.exams[try index(exam, in: study.file.exams, .valueExam)]
        let moving = try target.planItems(items)
        let slot: (day: LocalDate?, order: Double)
        switch (after, before, position) {
        case (let anchor?, nil, nil), (nil, let anchor?, nil):
            _ = try target.planItems([anchor])
            guard !items.contains(anchor), let found = study.planSlot(beside: anchor, after: after != nil, moving: items, in: target)
            else { throw ActionError.rule(String(localized: .errorPlanOrderWhere)) }
            slot = found
        case (nil, nil, let position?): slot = (day, position)
        default: throw ActionError.rule(String(localized: .errorPlanOrderWhere))
        }
        // 이미 그 날에 보이는 항목은 날을 고치지 않는다. 밀려서 오늘에 얹힌 항목이 오늘 안에서 자리만 바꿔도 밀린 것으로 남는다.
        let leaving = slot.day.map { day in moving.filter { study.shownDay(of: $0) != day }.map(\.id) } ?? []
        if let day = slot.day, !leaving.isEmpty {
            guard Exam.planDays(today: study.today, examDay: try ctx.examDay(of: target)).contains(day) else {
                throw ActionError.rule(String(localized: .errorPlanMoveDay))
            }
        }
        try ctx.edit(course) { f in
            try f.update(\.exams, exam) { e in
                let before = e.plan
                if let day = slot.day { e.movePlan(leaving, to: day) }
                e.orderPlan(items, at: slot.order)
                if e.plan != before { e.touch(by: ctx.device, at: ctx.now) }
            }
        }
    }
}
