import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "problem english", "노트의 정리에서 온 증명 문제와 그 풀이를 영어로 옮긴 글 쓰기. 문제집 PDF에는 노트의 글 대신 이 글이 찍힌다",
    discussion:
        "문제집의 문제와 풀이는 영어로 쓴다. 정리와 증명을 뜻을 바꾸지 않고 옮기고, 수식은 그대로 두며, 노트에 없는 내용을 더하지 않는다. 글은 문제의 글과 같은 LaTeX 본문이다. 풀이가 있는 정리는 --solution으로 풀이도 준다. 쓰기 전에 묶음을 노트의 지금 블록에 맞추고, 그 블록을 옮긴 글로 적는다. 노트에서 그 블록을 고치면 이 글은 예전 블록의 것이 되어 문제집에 쓰이지 않고, booklet make가 다시 옮기라고 알린다. 정리 묶음은 booklet theorems가 만들고 이름은 정리 노트의 제목이다. 옮길 정리는 booklet show가 표시한다.",
    done: "'{set}'의 정리에 영어 글을 썼습니다",
    examples: [#"cat statement.tex | folio problem english "EC4207/매칭 정리" "Theorem 1 Hall" --text - --solution proof.tex"#],
    phrases: ["정리 영어로 옮기기", "증명 문제 번역", "문제집 영어 글"], panel: true)
public struct ProblemEnglishWrite {
    @Arg var course: Course.ID
    /// 묶음
    @Arg var set: ProblemSet.ID
    /// 정리의 이름(Theorem 1 Hall)
    @Arg var problem: Problem.ID
    /// 정리의 진술을 영어로 옮긴 글
    @FromFile("statement.tex") var text: String
    /// 풀이(증명)를 영어로 옮긴 글. 풀이가 없는 정리에는 뺀다
    @FromFile("proof.tex") var solution: String?
    /// 옮긴 글과 풀이의 해시. 빼면 지금 문제의 글과 풀이를 옮긴 것으로 적는다
    @Hidden var source: String?

    public func run(_ ctx: ActionContext) throws {
        let file = try ctx.file(course)
        let noted = file.problemSets[try index(set, in: file.problemSets, .valueProblemSet)].noteId
        // 영어 글에는 옮긴 글의 해시를 함께 적는다. 묶음이 노트보다 뒤처져 있으면 예전 블록의 해시가 적혀, 문제집을 만들며 묶음을
        // 맞춘 뒤에는 방금 쓴 글이 쓰이지 않는다. 그래서 먼저 맞춘다. 읽지 못한 노트는 묶음을 건드리지 않고 알린다.
        let theorems = try noted.flatMap { id in file.notes.first { $0.id == id } }.map {
            try BookletDraft.theorems(of: $0, store: try ctx.store(course), settings: try ctx.settings())
        }
        try ctx.edit(course) { f in
            if let noted, let theorems { f.syncTheorems(theorems, of: noted, by: ctx.device, at: ctx.now) }
            try f.update(\.problemSets, set) { s in
                let i = try index(problem, in: s.problems, .valueProblem)
                guard let english = s.problems[i].english(text: text, solution: solution, source: source) else {
                    throw ActionError.rule(String(localized: .errorProblemEnglishIncomplete))
                }
                guard s.problems[i].english != english else { return }
                s.problems[i].english = english
                s.touch(by: ctx.device, at: ctx.now)
            }
        }
    }
}
