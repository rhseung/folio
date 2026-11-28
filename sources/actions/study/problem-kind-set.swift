import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "problem kind", "문제를 증명 문제나 풀이 문제로 옮기기. 증명 문제집과 문제풀이 문제집 가운데 어디에 뜰지가 바뀐다",
    discussion: "종류를 적지 않은 문제는 글에 증명하라는 말이 있는 서술형만 증명으로 본다. 옮긴 종류는 문제에 적혀 그 어림보다 앞선다.",
    done: "{problem}번을 {kind} 문제로 옮겼습니다", examples: [#"folio problem kind "EC4207/Exercise 1" 3a proof"#],
    phrases: ["증명 문제로", "풀이 문제로", "문제 종류 바꾸기"], panel: true)
public struct ProblemKindSet {
    @Arg var course: Course.ID
    /// 묶음
    @Arg var set: ProblemSet.ID
    /// 문제 번호
    @Arg var problem: Problem.ID
    /// 종류: proof(증명), solve(풀이)
    @Arg var kind: ProblemKind

    public func run(_ ctx: ActionContext) throws {
        try ctx.edit(course) { f in
            try f.update(\.problemSets, set) { s in
                // 노트의 정리 묶음은 노트의 블록을 따라가므로, 옮겨도 다음에 맞출 때 증명으로 돌아온다.
                guard s.source != .note else { throw ActionError.rule(String(localized: .errorProblemKindTheorem)) }
                let i = try index(problem, in: s.problems, .valueProblem)
                guard s.problems[i].kind != kind else { return }
                s.problems[i].kind = kind
                s.touch(by: ctx.device, at: ctx.now)
            }
        }
    }
}
