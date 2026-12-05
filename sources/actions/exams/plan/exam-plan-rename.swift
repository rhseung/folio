import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "exam plan rename", "공부 계획 줄에 이름 붙이기. 같은 날 같은 이름을 붙인 정리 노트 단계는 한 줄로 묶인다",
    discussion:
        "이름을 붙인 줄은 노트 번호와 단계 대신 그 이름으로 보이고, 묶은 줄은 노트마다의 단계를 체크 목록으로 보인다. 노트마다의 문제집과 진행은 그대로다. 다른 날의 단계는 같은 이름이어도 그 날의 줄로 따로 선다. 이름을 붙인 항목은 옮긴 항목처럼 다시 놓아도 그 날에 남는다. 빈 이름을 주면 이름을 지우고 노트마다의 줄로 돌아간다.",
    done: "{items}의 줄 이름을 바꿨습니다",
    examples: [#"folio exam plan rename EC4207/기말고사 "기말 01 Hall의 정리 문제풀이" "기말 02 증가 경로 문제풀이" --title "퀴즈 대비 문제풀이""#],
    phrases: ["줄 이름", "이름 바꾸기", "여러 노트 묶기", "한 줄로"], panel: true)
public struct ExamPlanRename {
    @Arg var course: Course.ID
    /// 시험
    @Arg var exam: Exam.ID
    /// 정리 노트의 단계. "<노트> <단계>"나 UUID다
    @Arg var items: [ExamPlanItem.ID]
    /// 줄 이름. 빈 이름은 이름을 지운다
    var title: String

    public func run(_ ctx: ActionContext) throws {
        let file = try ctx.file(course)
        let target = file.exams[try index(exam, in: file.exams, .valueExam)]
        guard try target.planItems(items).allSatisfy({ $0.target.kind == .note }) else {
            throw ActionError.rule(String(localized: .errorPlanRenameNotNote))
        }
        try ctx.edit(course) { f in
            try f.update(\.exams, exam) { e in
                let before = e.plan
                e.renamePlan(items, to: title)
                if e.plan != before { e.touch(by: ctx.device, at: ctx.now) }
            }
        }
    }
}
