import Foundation
import Testing

@testable import FolioMarkdown

private func embeds(_ notes: [String: String], own: String? = "Host", math: [String: String] = [:]) -> NoteEmbeds {
    NoteEmbeds(key: own, labels: .init(missing: "MISSING", loop: "LOOP", tooDeep: "DEEP")) { link in
        notes[link.target].map { NoteEmbeds.Note(key: link.target, text: $0, math: math[link.target]) }
    }
}

private func page(_ text: String, _ notes: [String: String], own: String? = "Host", math: [String: String] = [:]) -> String {
    HTMLRenderer.blocks(ParsedNote(text), embeds: embeds(notes, own: own, math: math)).map(\.html).joined()
}

struct NoteSectionTests {
    let note = ParsedNote(
        """
        ---
        id: x
        ---
        # 매칭

        소개

        ## 정의

        짝짓기는 간선 집합이다. ^def

        ### 예시

        - 하나
            - 안쪽 ^inner
        - 둘 ^two

        ## 정리

        > [!theorem] Berge
        > 증강 경로가 없다. ^berge

        끝
        """)

    @Test func aHeadingRunsToTheNextOneAsHigh() {
        #expect(note.section(heading: "정의", block: nil) == "## 정의\n\n짝짓기는 간선 집합이다. ^def\n\n### 예시\n\n- 하나\n    - 안쪽 ^inner\n- 둘 ^two")
        #expect(note.section(heading: "정리", block: nil) == "## 정리\n\n> [!theorem] Berge\n> 증강 경로가 없다. ^berge\n\n끝")
        // Obsidian은 대소문자를 무시하고 제목의 글을 맞춘다.
        #expect(note.section(heading: " 예시 ", block: nil)?.hasPrefix("### 예시\n") == true)
        #expect(note.section(heading: "없는 제목", block: nil) == nil)
    }

    // 닫히지 않은 `$$`는 뒤의 줄을 모두 한 줄로 옮겨, 두 제목이 같은 줄에서 시작한다. 거꾸로 된 범위로 멈추지 않아야 한다.
    @Test func anUnclosedDisplayMathDoesNotReverseTheSection() {
        let broken = "# 제목\n$$\nx\n```py\ny\n```\n## 앞\n본문\n## 뒤\n끝"
        #expect(ParsedNote(broken).section(heading: "앞", block: nil) != nil)
        #expect(ParsedNote(broken).section(heading: "뒤", block: nil) != nil)
        #expect(!page("![[Broken#앞]]", ["Broken": broken]).isEmpty)
    }

    @Test func aBlockIsItsParagraphItemOrCallout() {
        #expect(note.section(heading: nil, block: "def") == "짝짓기는 간선 집합이다. ^def")
        #expect(note.section(heading: nil, block: "inner") == "- 안쪽 ^inner")
        #expect(note.section(heading: nil, block: "two") == "- 둘 ^two")
        #expect(note.section(heading: nil, block: "berge") == "> [!theorem] Berge\n> 증강 경로가 없다. ^berge")
        #expect(note.section(heading: nil, block: "nope") == nil)
    }

    @Test func noFragmentIsTheWholeBody() {
        #expect(note.section(heading: nil, block: nil) == note.body)
    }
}

struct EmbedTests {
    @Test func anEmbedDrawsThePartItPointsAt() {
        let html = page("앞\n\n![[Other#정의]]\n\n뒤", ["Other": "# 제목\n\n## 정의\n\n내용 **굵게** ^c1\n\n## 다음\n\n빠짐"])
        #expect(html.contains("<div class=\"embed\"><a class=\"embed-title\" href=\"folio://note/Other#정의\">Other › 정의</a>"), "\(html)")
        #expect(html.contains("<h2>정의</h2>") && html.contains("<p>내용 <strong>굵게</strong></p>"), "\(html)")
        #expect(!html.contains("빠짐"))
        #expect(!html.contains("id=\"^c1\"") && !html.contains("id=\"정의\""))
    }

    @Test func aBlockEmbedDrawsTheBlock() {
        let html = page("![[Other#^c1]]", ["Other": "위\n\n- 항목 ^c1\n- 다른 항목"])
        #expect(html.contains("<li>항목</li>") && !html.contains("다른 항목"), "\(html)")
    }

    @Test func anEmbedWithTextAroundItStaysALink() {
        let html = page("보기: ![[Other]] 참고", ["Other": "내용"])
        #expect(html.contains("<a class=\"embed\" href=\"folio://note/Other\">Other</a>") && !html.contains("내용"), "\(html)")
    }

    @Test func embedsOnTheirOwnLinesAreBlocksInOrder() {
        let html = page("![[A]]\n![[B]]", ["A": "에이", "B": "비"])
        let a = try! #require(html.range(of: "에이")), b = try! #require(html.range(of: "비"))
        #expect(a.lowerBound < b.lowerBound && !html.contains("<p><div"), "\(html)")
    }

    @Test func aMissingNoteOrHeadingSaysSo() {
        #expect(
            page("![[Gone]]", [:]).contains(
                "<div class=\"embed embed-empty\"><a class=\"embed-title\" href=\"folio://note/Gone\">Gone</a><p class=\"embed-note\">MISSING</p></div>"
            ))
        #expect(page("![[Other#없음]]", ["Other": "# 있음"]).contains("MISSING"))
    }

    @Test func aNoteInsideItselfIsDrawnOnce() {
        let html = page("![[A]]", ["A": "에이\n\n![[B]]", "B": "비\n\n![[A]]"])
        #expect(html.components(separatedBy: "에이").count == 2 && html.components(separatedBy: "LOOP").count == 2, "\(html)")
        #expect(page("![[Host]]", ["Host": "![[Host]]"], own: "Host").contains("LOOP"))
        #expect(!page("![[Host#끝]]\n\n# 끝\n\n마지막", ["Host": "![[Host#끝]]\n\n# 끝\n\n마지막"]).contains("LOOP"))
    }

    @Test func aChainStopsAtTheDepthLimit() {
        let notes = Dictionary(uniqueKeysWithValues: (0...9).map { ("N\($0)", "층 \($0)\n\n![[N\($0 + 1)]]") })
        let html = page("![[N0]]", notes)
        #expect(html.contains("층 \(NoteEmbeds.depth - 1)") && !html.contains("층 \(NoteEmbeds.depth)"), "\(html)")
        #expect(html.contains("DEEP"))
    }

    @Test func anEmbeddedNoteKeepsItsMathSyntax() {
        #expect(page("![[A]]", ["A": "$x$"], math: ["A": "asciimath"]).contains("<div class=\"embed\" data-math=\"asciimath\">"))
    }

    @Test func filesAreNotDrawnAsNotes() {
        #expect(page("![[그림.png]]", ["그림.png": "x"]).contains("<a class=\"embed\" href="))
        #expect(page("![[v1.2]]", ["v1.2": "버전"]).contains("버전"))
    }

    @Test func withoutEmbedsTheLinkStays() {
        let html = HTMLRenderer.blocks(ParsedNote("![[Other]]")).map(\.html).joined()
        #expect(html == "<p><a class=\"embed\" href=\"folio://note/Other\">Other</a></p>\n")
    }
}

struct BlockReferencePreviewTests {
    @Test func aReferenceCarriesItsBlock() {
        let html = page("본문 [[Other#^c1|보기]] 끝 ^mine", ["Other": "위\n\n정의 $x$ ^c1\n\n아래"], math: ["Other": "latex"])
        #expect(
            html.contains(
                "<a class=\"wikilink\" href=\"folio://note/Other#^c1\">보기</a><template class=\"ref-preview\" data-math=\"latex\"><p>정의 <span class=\"math\">x</span></p>\n</template> 끝"
            ), "\(html)")
        #expect(html.hasPrefix("<p id=\"^mine\">"))
    }

    @Test func aMissingBlockSaysSo() {
        #expect(
            page("[[Other#^gone]]", ["Other": "x"]).contains(
                "<template class=\"ref-preview\"><p class=\"embed-note\">MISSING</p></template>"))
    }

    @Test func otherLinksCarryNothing() {
        #expect(
            !page("[[Other#제목]] [[Other]] [[material:6F1D2C4E-8A3B-4F5E-9C1D-2B7A8E0F3D41#page=2]]", ["Other": "# 제목"]).contains("template")
        )
    }

    @Test func previewsDoNotNest() {
        let html = page("[[A#^a]]", ["A": "에이 [[A#^a]] ^a"])
        #expect(html.components(separatedBy: "<template").count == 2, "\(html)")
    }

    @Test func aTitleWithAnAmpersandIsFound() {
        #expect(page("[[R&D#^x]]", ["R&D": "찾음 ^x"]).contains("찾음"))
    }

    @Test func theSourceGetsThePreviewsCard() {
        let notes = ["R&D": "위\n\n정의 $x$ [[R&D#^c1]] ^c1\n\n아래"]
        let found = embeds(notes, math: ["R&D": "asciimath"])
        let card = HTMLRenderer.referenceCard(WikiLink.all(in: "[[R&D#^c1|보기]]")[0], embeds: found)
        #expect(card?.math == "asciimath")
        #expect(
            page("[[R&D#^c1|보기]]", notes, math: ["R&D": "asciimath"]).contains(
                "<template class=\"ref-preview\" data-math=\"asciimath\">\(card?.html ?? "-")</template>"))
        #expect(card?.html.contains("template") == false)
        #expect(
            HTMLRenderer.referenceCard(WikiLink.all(in: "[[R&D#^gone]]")[0], embeds: found)?.html == "<p class=\"embed-note\">MISSING</p>")
        for other in ["[[R&D]]", "[[R&D#위]]", "[[그림.png#^c1]]"] {
            #expect(HTMLRenderer.referenceCard(WikiLink.all(in: other)[0], embeds: found) == nil, "\(other)")
        }
    }
}
