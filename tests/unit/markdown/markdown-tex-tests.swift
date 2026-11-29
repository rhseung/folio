import Foundation
import Testing

@testable import FolioMarkdown

struct MarkdownTeXTests {
    @Test func proseKeepsMathAndEscapesWhatTeXWouldRead() {
        let tex = MarkdownTeX.body("모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$이면 100%_확실히_ **포화**한다. ^hall")
        #expect(tex == "모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$이면 100\\%\\emph{확실히} \\textbf{포화}한다.")
        #expect(MarkdownTeX.body("a_b & c#d {e} ~f") == "a\\_b \\& c\\#d \\{e\\} \\textasciitilde{}f")
        // 따옴표는 TeX의 표기로 낸다. 굽은 따옴표 글자로 두면 문제집의 한글 조판이 그 뒤를 띄운다. 곧은 따옴표로 두면 TeX이 쌍의
        // 앞뒤를 모두 닫는 따옴표로 찍는다.
        #expect(MarkdownTeX.body("a router's \"best-effort\" service") == "a router's ``best-effort'' service")
        #expect(MarkdownTeX.body("'quoted' and \u{201C}인용\u{201D}") == "`quoted' and ``인용''")
        #expect(MarkdownTeX.body("\u{201C}\u{2018}a\u{2019}\u{201D}") == "``{}`a'{}''")
        #expect(MarkdownTeX.body("`printf(\"x\")`") == "\\texttt{printf(\"x\")}")
        // 한 문단의 물결표 둘은 범위 두 개다. 파서가 그 사이를 취소선으로 읽어도 물결표가 남는다.
        #expect(
            MarkdownTeX.body("pkt2~5를 두고 번호 0~7을 씁니다.") == "pkt2\\textasciitilde{}5를 두고 번호 0\\textasciitilde{}7을 씁니다.")
    }

    @Test func aWrappedParagraphIsOneLineAndABlankLineSplitsParagraphs() {
        // 문제의 글에서 줄 끝은 줄바꿈으로 그려진다. 손으로 꺾은 줄을 그대로 두면 PDF와 화면의 줄이 달라진다.
        #expect(MarkdownTeX.body("첫 줄이\n이어진다.\n\n둘째 문단.") == "첫 줄이 이어진다.\n\n둘째 문단.")
    }

    // 문제의 글은 화면이 줄 끝마다 줄을 바꿔 그린다. 문제집도 같은 자리에서 줄을 바꿔야 줄을 나눠 쓴 풀이가 한 문단으로 붙지 않는다.
    @Test func aProblemsLineEndsStayLineBreaks() {
        #expect(MarkdownTeX.body("(a) 0\n(b) 1\n\n끝", keepsLineEnds: true) == "(a) 0 \\\\{}\n(b) 1\n\n끝")
        #expect(MarkdownTeX.body("- 첫 줄\n  이어진 줄", keepsLineEnds: true) == "\\begin{itemize}\n\\item 첫 줄 \\\\{}\n이어진 줄\n\\end{itemize}")
        // 범위가 줄마다 하나여도 한 문단이면 파서가 물결표 둘을 취소선으로 묶는다. 줄바꿈과 물결표가 모두 남는다.
        #expect(
            MarkdownTeX.body("16~23 안\n24~31 안", keepsLineEnds: true)
                == "16\\textasciitilde{}23 안 \\\\{}\n24\\textasciitilde{}31 안")
        // 다음 줄이 `[`나 `*`로 시작해도 `\\\\`가 그것을 인자로 읽지 않게 `{}`로 뗀다. 손으로 넣은 줄바꿈(줄 끝의 공백 둘)도 같다.
        #expect(MarkdownTeX.body("(a) 정답\n[참고] 이유", keepsLineEnds: true) == "(a) 정답 \\\\{}\n[참고] 이유")
        #expect(MarkdownTeX.body("첫 줄  \n[둘째 줄]") == "첫 줄 \\\\{}\n[둘째 줄]")
        // 화면은 `{}`를 그리지 않는다.
        #expect(LaTeXText.markdown("첫 줄 \\\\{}\n[둘째 줄]") == LaTeXText.markdown("첫 줄 \\\\\n[둘째 줄]"))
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

    // 그림은 빼지만, 부르는 쪽이 자리를 남길 수 있다. 증명의 그림은 풀이집에 찍어야 한다. 화면은 그 자리를 그리지 않는다.
    @Test func aFigureLeavesAPlaceOnlyWhenTheCallerAsks() {
        let proof = "![멈춘 상태](assets/stop.svg)\n\n1. 첫 단계\n\n   ![둘째 그림](assets/second.svg)\n2. 끝 $\\square$"
        #expect(MarkdownTeX.body(proof) == "\\begin{enumerate}\n\\item 첫 단계\n\\item 끝 $\\square$\n\\end{enumerate}")
        let kept = MarkdownTeX.body(proof, figure: { "\\notefigure{\($0)}" })
        #expect(
            kept
                == "\\notefigure{assets/stop.svg}\n\n\\begin{enumerate}\n\\item 첫 단계\n\n\\notefigure{assets/second.svg}\n\\item 끝 $\\square$\n\\end{enumerate}"
        )
        #expect(LaTeXText.markdown(kept) == LaTeXText.markdown(MarkdownTeX.body(proof)))
        #expect(LaTeXText.markdown("\\notefigure{assets/a.svg}\n\n\\textbf{끝}") == "**끝**")
    }
}
