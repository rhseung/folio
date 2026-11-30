import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "problem save", "JSON 파일의 문제를 묶음에 넣거나 같은 ID의 문제를 바꾸기",
    discussion: "파일은 course.json의 problems와 같은 필드 이름을 쓰는 Problem 배열이다. id가 없는 문제는 새로 넣는다. "
        + "--groups의 지문은 같은 번호의 지문을 바꾸고, 없는 번호는 넣는다.",
    done: "문제 묶음 '{set}'에 문제 {problems}을(를) 저장했습니다", examples: [#"folio problem save "EC4207/Exercise 1" --file problems.json"#],
    phrases: ["문제 수정", "정답 넣기", "문제 단원 바꾸기"], panel: true)
public struct ProblemSave {
    @Arg var course: Course.ID
    /// 묶음
    @Arg var set: ProblemSet.ID
    /// 문제 JSON 파일. -이면 표준 입력
    @CLIName("file") @FromFile var problems: [Problem]
    /// 지문 JSON 파일(ProblemGroup 배열). 같은 번호의 지문을 바꾼다
    @CLIName("groups") @FromFile var groups: [ProblemGroup]?

    public func run(_ ctx: ActionContext) throws {
        try ctx.edit(course) { f in
            try f.update(\.problemSets, set) { s in
                for p in problems {
                    if let i = s.problems.firstIndex(where: { $0.id == p.id }) { s.problems[i] = p } else { s.problems.append(p) }
                }
                for var g in groups ?? [] {
                    // 다시 그린 그림(`ProblemArt`)이 지문의 ID로 묶여 있으므로, 파일에 ID가 없는 지문은 번호로 찾아 그 ID를 지킨다.
                    if let i = s.groups.firstIndex(where: { $0.id == g.id || $0.number == g.number }) {
                        g.id = s.groups[i].id
                        s.groups[i] = g
                    } else {
                        s.groups.append(g)
                    }
                }
                s.touch(by: ctx.device, at: ctx.now)
            }
        }
    }
}
