import FolioCore
import FolioDomain
import Foundation

extension ClaudeClient {
    // 정리 노트의 정리 하나와 그 풀이를 문제집에 찍을 영어로 옮긴다(#577). 사용자는 이 글을 보고 증명을 외워 쓰고 채점받으므로,
    // 뜻과 수식을 그대로 두고 노트에 없는 것을 더하지 않게 한다. 풀이가 없는 정리의 풀이를 새로 쓰는 일은 `drawProblemArt`가 맡는다.
    public func translateTheorem(_ job: ProblemEnglish.Job) async throws -> ProblemEnglishDraft {
        let system: [ContentBlock] = [
            .text(
                """
                You translate one theorem from a university student's study note, and its proof when one is given, into \
                English for a printed proof booklet. The student reproduces the proof by hand and is graded against your \
                text, so the English must say exactly what the note says.

                - Translate faithfully and completely. Keep every claim, condition and step in the note's order. Never add, \
                drop, strengthen, weaken, reorder or explain anything, and never fill in a step or finish a proof that the \
                note leaves sketchy or incomplete.
                - Copy all mathematics unchanged: everything inside $...$, $$...$$, \\[...\\] and math environments, and \
                every symbol, number, label and person's name. Translate words inside \\text{...}.
                - Use the standard English terms of the field and the usual phrasing of mathematical writing.
                - The text is LaTeX body source. Keep its markup as it is (blank lines between paragraphs, \\\\, \\textbf{}, \
                \\emph{}, \\texttt{}, itemize and enumerate) and never introduce Markdown, a preamble, or new commands or \
                environments.
                - Text that is already in English is returned as it is.
                - "text" is the statement. "solution" is the proof, or null when no proof is given. Never write a proof that \
                was not given.
                """, cache: true),
            .text(MathWriting.rule, cache: true),
        ]
        var ask = "<theorem name=\"\(job.number)\">\n\(job.text)\n</theorem>"
        ask += job.solution.map { "\n<proof>\n\($0)\n</proof>" } ?? "\nNo proof is given: set \"solution\" to null."
        return try await run(
            .problemEnglish, ProblemEnglishDraft.self, system: system, messages: [Message(role: .user, content: [.text(ask)])])
    }
}
