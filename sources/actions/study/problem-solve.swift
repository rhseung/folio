import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "problem solve", "문제를 풀고 채점한 결과를 기록",
    discussion: "정리 노트의 문제집으로 낸 풀이의 채점은 --booklet에 그 노트를 준다. 계획의 증명과 문제풀이 단계는 문제집으로 받은 채점만 센다.",
    effect: .logs, done: "{problem}번을 {verdict}(으)로 기록했습니다",
    examples: [
        #"folio problem solve "EC4207/Exercise 1" 2 correct --basis solution"#,
        #"folio problem solve "EC4207/Exercise 1" 3a wrong --reason concept --answer "K_{3,3}""#,
    ],
    phrases: ["풀었", "못 풀", "문제 풀이 결과", "맞았", "틀렸"], panel: true)
public struct ProblemSolve {
    /// 풀이 기록 ID. 빼면 만든다
    @Hidden var id: UUID?
    @Arg var course: Course.ID
    /// 묶음
    @Arg var set: ProblemSet.ID
    /// 문제 번호
    @Arg var problem: Problem.ID
    /// 판정: correct, partial, wrong
    @Arg var verdict: Verdict
    /// 채점 근거: key(정답), solution(풀이), claude, user(직접)
    var basis: GradeBasis = .user
    /// 푼 방법: typing, handwriting, mock
    var mode: SolveMode = .typing
    /// 낸 답
    var answer: String?
    /// 참거짓을 고른 이유 한 줄
    var why: String?
    /// 틀린 이유: concept, method, calculation, misread, time
    var reason: WrongReason?
    /// 채점이 남긴 말
    var feedback: [String] = []
    /// 이 채점을 진행으로 세는 문제집의 정리 노트. 그 노트의 문제집 가운데 이 문제가 든 문제집에 센다
    var booklet: Note.ID?
    /// 한 번에 이어 푼 묶음의 ID. 문제집 페이지는 문제집의 ID를 적는다
    @Hidden var run: UUID?

    public func run(_ ctx: ActionContext) throws {
        let s = try index(set, in: try ctx.file(course).problemSets, .valueProblemSet)
        _ = try index(problem, in: try ctx.file(course).problemSets[s].problems, .valueProblem)
        // 계획의 증명과 문제풀이 단계는 문제집의 ID가 적힌 채점만 센다. 명령줄과 패널은 ID 대신 노트로 문제집을 가리킨다.
        var run = run
        if let booklet, run == nil {
            let file = try ctx.file(course)
            let booklets = ProblemKind.allCases.compactMap { file.booklet(note: booklet, kind: $0) }
            guard let made = booklets.first(where: { $0.problems.contains(problem) }) else {
                throw ActionError.rule(String(localized: .errorSolveNotInBooklet))
            }
            run = made.id
        }
        let id = id ?? NewID.make("problem-solve-event")
        try ctx.log(
            ProblemSolveEvent(
                id: id, setId: set, problemId: problem, mode: mode, runId: run, answer: answer,
                why: why?.isEmpty == false ? why : nil, verdict: verdict, basis: basis,
                reason: verdict.isMistake ? reason : nil, feedback: feedback),
            course: course)
        ctx.made(id)
    }
}
