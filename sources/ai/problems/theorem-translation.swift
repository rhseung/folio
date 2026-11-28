import FolioCore
import FolioDomain
import Foundation

extension ClaudeClient {
    // 정리 노트의 정리 하나와 그 풀이를 문제집에 찍을 영어로 옮긴다(#577). 사용자는 이 글을 보고 증명을 외워 쓰고 채점받으므로,
    // 뜻과 수식을 그대로 두고 노트에 없는 것을 더하지 않게 한다. 풀이가 없는 정리의 풀이를 새로 쓰는 일은 `drawProblemArt`가 맡는다.
    // 칸 머리에 찍는 이름도 함께 옮긴다. 노트의 블록 제목은 한국어이거나 출처가 붙어 있고, 이름과 진술을 따로 옮기면 같은 용어가
    // 다르게 옮겨진다.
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
                - "name" is the theorem's heading in the booklet, made from the name attribute, which is the block's \
                heading as the note has it. Keep its leading kind and number exactly as given ("Theorem 4.1", "Lemma 2") \
                and translate the title after them into a short English title, with the same terms as in "text". Write \
                people's names in their original spelling (Hall, Tutte, Petersen), never transliterated, and keep math \
                inside $...$ as LaTeX. Leave out everything that is not the name: source notes such as a textbook \
                number, a slide or page reference or a trailing remark in parentheses ("(교재 3.1.11)", "(보충)"), and \
                link markup ("[West p.110](folio://...)"). A heading with no title stays as it is ("Corollary 1"). "name" \
                is one line of plain text with no Korean and no markup.
                """, cache: true),
            .text(MathWriting.rule, cache: true),
        ]
        var ask = "<theorem name=\"\(job.number)\">\n\(job.text)\n</theorem>"
        ask += job.solution.map { "\n<proof>\n\($0)\n</proof>" } ?? "\nNo proof is given: set \"solution\" to null."
        return try await run(
            .problemEnglish, ProblemEnglishDraft.self, system: system, messages: [Message(role: .user, content: [.text(ask)])])
    }

    // 정리 노트의 제목을 문제집에 찍을 영어 제목으로 옮긴다(#577). 제목은 표지와 머리말, 절 제목, 칸 머리에 찍힌다. 용어를 그
    // 과목의 말로 고르도록 과목 이름을 함께 준다.
    public func translateNoteTitle(_ job: NoteEnglishTitle.Job, course: String) async throws -> NoteEnglishTitleDraft {
        let system: [ContentBlock] = [
            .text(
                """
                You translate the title of a university student's study note into English. The title is printed on the \
                cover, the running head and the section headings of an English problem booklet for the course.

                - Write a short English title in title case that says what the note's title says. Never add or drop a topic.
                - Keep numbers and ordering prefixes in place and translate the words around them ("기말 02" becomes \
                "Final 02", "중간 1" becomes "Midterm 1").
                - Write people's names in their original spelling, never transliterated, and use the standard English terms \
                of the course's field ("기말 02 Tutte와 Petersen 정리" becomes "Final 02 Tutte's and Petersen's Theorems").
                - A title that is already in English is returned as it is.
                - "title" is one line of plain text with no Korean, no quotation marks and no markup.
                """, cache: true)
        ]
        let ask = "<course>\(course)</course>\n<title>\(job.title)</title>"
        return try await run(
            .problemEnglish, NoteEnglishTitleDraft.self, system: system, messages: [Message(role: .user, content: [.text(ask)])])
    }
}
