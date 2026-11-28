import Foundation
import Testing

@testable import FolioMarkdown

struct MarkdownTeXTests {
    @Test func proseKeepsMathAndEscapesWhatTeXWouldRead() {
        let tex = MarkdownTeX.body("모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$이면 100%_확실히_ **포화**한다. ^hall")
        #expect(tex == "모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$이면 100\\%\\emph{확실히} \\textbf{포화}한다.")
        #expect(MarkdownTeX.body("a_b & c#d {e} ~f") == "a\\_b \\& c\\#d \\{e\\} \\textasciitilde{}f")
    }

    @Test func aWrappedParagraphIsOneLineAndABlankLineSplitsParagraphs() {
        // 문제의 글에서 줄 끝은 줄바꿈으로 그려진다. 손으로 꺾은 줄을 그대로 두면 PDF와 화면의 줄이 달라진다.
        #expect(MarkdownTeX.body("첫 줄이\n이어진다.\n\n둘째 문단.") == "첫 줄이 이어진다.\n\n둘째 문단.")
    }

    @Test func listsAndDisplayMathBecomeEnvironments() {
        let tex = MarkdownTeX.body("경우를 나눈다.\n\n1. $|X| = 1$\n2. 나머지\n   - 안쪽\n\n$$\n|M| = |X|\n$$\n")
        #expect(
            tex == """
                경우를 나눈다.

                \\begin{enumerate}
                \\item $|X| = 1$
                \\item 나머지

                \\begin{itemize}
                \\item 안쪽
                \\end{itemize}
                \\end{enumerate}

                \\[
                |M| = |X|
                \\]
                """)
    }

    @Test func noteSyntaxMathGoesThroughTheConverterAndTeXFencesDoNot() {
        let upper: (String) -> String = { "<" + $0 + ">" }
        let tex = MarkdownTeX.body("$a/b$\n\n```math\n\\frac{a}{b}\n```\n\n```asciimath\nsum x\n```", syntax: .asciimath, asciimath: upper)
        #expect(tex == "$<a/b>$\n\n\\[\n\\frac{a}{b}\n\\]\n\n\\[\n<sum x>\n\\]")
        // TeX 노트의 수식은 그대로 두고, AsciiMath 펜스만 바꾼다.
        #expect(MarkdownTeX.body("$a/b$\n\n```am\nsum x\n```", asciimath: upper) == "$a/b$\n\n\\[\n<sum x>\n\\]")
    }

    @Test func linksFootnotesAndImagesLeaveOnlyTheirWords() {
        #expect(MarkdownTeX.body("[[기말 01 매칭의 기초|매칭]]과 [[Notes/증가 경로#정의]]를 쓴다[^1]. ![[그림.png]]") == "매칭과 증가 경로를 쓴다.")
        #expect(MarkdownTeX.body("`make_pkt(ACK)`를 [부른다](https://example.com).") == "\\texttt{make\\_pkt(ACK)}를 부른다.")
    }
}
