import Foundation
import Markdown

// 노트의 마크다운 조각을 LaTeX 본문으로 옮긴다. 문제집 PDF는 문제의 글을 LaTeX 본문 그대로 넣는데(#575), 정리 노트의 정리와
// 증명은 마크다운이다. 문제의 글이 쓰는 부분집합(`LaTeXText`가 읽는 것)만 낸다: 빈 줄 문단, 굵게와 기울임, 코드, 목록, 수식.
// 그 부분집합에 없는 것(그림, 임베드, 각주)은 빼고, 표는 줄마다 칸을 띄어 적는다. 앱이 같은 글을 화면에도 그리기 때문이다.
// 그림만은 부르는 쪽이 자리를 남길 수 있다(`figure`). 증명의 그림은 풀이집에 찍어야 하기 때문이다.
public enum MarkdownTeX {
    // `syntax`는 노트의 수식 문법이고 `$…$`와 `$$…$$`가 따른다. `asciimath`는 AsciiMath 수식을 TeX로 바꾼다. 변환기는 웹 번들에
    // 있어서 부르는 쪽이 넘긴다. `figure`는 그림(`![](경로)`)의 경로를 받아 그 자리에 둘 글을 준다. 주지 않으면 그림을 뺀다.
    // `asciimath`가 앞이어야 한다. 이름 없이 뒤에 붙인 클로저는 앞쪽 인자에 묶이므로, 차례를 바꾸면 변환기가 그림 자리에 쓰인다.
    // `keepsLineEnds`는 문단 안의 줄 끝을 줄바꿈으로 둔다. 문제로 찍는 글(문제의 글, 정리의 진술)은 화면이 줄 끝마다 줄을 바꿔
    // 그리므로 문제집도 같은 자리에서 줄을 바꾼다. 풀이로 찍는 증명은 문단으로 이어 찍는다.
    public static func body(
        _ markdown: String, syntax: MathFence.Syntax = .latex, keepsLineEnds: Bool = false,
        asciimath: (String) -> String = { $0 }, figure: (String) -> String = { _ in "" }
    ) -> String {
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map { BlockID.strip(String($0)).text }
        let document = Document(parsing: MathProtection.protect(lines.joined(separator: "\n")))
        return withoutActuallyEscaping(asciimath) { asciimath in
            withoutActuallyEscaping(figure) { figure in
                var writer = Writer(syntax: syntax, keepsLineEnds: keepsLineEnds, asciimath: asciimath, figure: figure)
                return writer.blocks(Array(document.children))
            }
        }
    }

    // 줄바꿈이다. `\\` 뒤의 `{}`는 다음 줄의 첫 글자를 `\\`에서 떼어 놓는다. 떼지 않으면 다음 줄이 `[참고]`처럼 `[`로 시작할 때
    // TeX이 그것을 줄 간격 인자로 읽어 컴파일이 멈추고, `*`로 시작하면 그 별표가 사라진다. `\relax`로도 뗄 수 있지만 화면의
    // `LaTeXText`가 그 낱말을 글로 그린다. `{}`는 화면에서 사라진다.
    static let lineBreak = " \\\\{}\n"

    // 사람이 쓴 글을 LaTeX 글자로 바꾼다.
    public static func escaped(_ text: String) -> String {
        text.map { c -> String in
            switch c {
            case "\\": "\\textbackslash{}"
            case "~": "\\textasciitilde{}"
            case "^": "\\textasciicircum{}"
            case "#", "$", "%", "&", "_", "{", "}": "\\\(c)"
            default: String(c)
            }
        }.joined()
    }

    private struct Writer {
        let syntax: MathFence.Syntax
        let keepsLineEnds: Bool
        let asciimath: (String) -> String
        let figure: (String) -> String

        func tex(_ source: String, _ written: MathFence.Syntax) -> String {
            let source = source.trimmingCharacters(in: .whitespacesAndNewlines)
            return written == .asciimath ? asciimath(source) : source
        }

        mutating func blocks(_ nodes: [Markup]) -> String {
            nodes.map { block($0) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        }

        mutating func block(_ node: Markup) -> String {
            switch node {
            case let p as Paragraph:
                return inlines(Array(p.inlineChildren)).trimmingCharacters(in: .whitespaces)
            case let h as Heading:
                return "\\textbf{\(inlines(Array(h.inlineChildren)))}"
            case let c as CodeBlock:
                let code = c.code.trimmingCharacters(in: .newlines)
                if c.language == MathProtection.blockLanguage { return "\\[\n\(tex(code, syntax))\n\\]" }
                if let fence = MathFence.syntax(c.language) { return "\\[\n\(tex(code, fence))\n\\]" }
                return code.split(separator: "\n", omittingEmptySubsequences: false).map { "\\texttt{\(MarkdownTeX.escaped(String($0)))}" }
                    .joined(separator: MarkdownTeX.lineBreak)
            case let l as UnorderedList:
                return list("itemize", Array(l.listItems))
            case let l as OrderedList:
                return list("enumerate", Array(l.listItems))
            case let t as Markdown.Table:
                let rows = [Array(t.head.cells)] + t.body.rows.map { Array($0.cells) }
                return rows.map { row in row.map { inlines(Array($0.inlineChildren)) }.joined(separator: " \\quad ") }
                    .joined(separator: MarkdownTeX.lineBreak)
            case is ThematicBreak, is HTMLBlock:
                return ""
            default:
                return blocks(Array(node.children))
            }
        }

        mutating func list(_ environment: String, _ items: [ListItem]) -> String {
            let body = items.map { "\\item " + blocks(Array($0.children)) }
            return (["\\begin{\(environment)}"] + body + ["\\end{\(environment)}"]).joined(separator: "\n")
        }

        // 파서는 닫히지 않은 대괄호에서 글을 여러 마디로 끊는다. 위키 링크가 한 마디에 담기도록 이웃한 글을 이어서 읽는다.
        mutating func inlines(_ nodes: [Markup]) -> String {
            var out = "", run = ""
            for node in nodes {
                if let text = node as? Markdown.Text {
                    run += text.string
                    continue
                }
                out += Self.quoted(MarkdownTeX.escaped(Self.plain(run))) + inline(node)
                run = ""
            }
            return out + Self.quoted(MarkdownTeX.escaped(Self.plain(run)))
        }

        mutating func inline(_ node: Markup) -> String {
            switch node {
            case let c as InlineCode:
                if c.code.first == MathProtection.marker { return "$\(tex(String(c.code.dropFirst()), syntax))$" }
                return "\\texttt{\(MarkdownTeX.escaped(c.code))}"
            case let e as Emphasis:
                return "\\emph{\(inlines(Array(e.children)))}"
            case let s as Strong:
                return "\\textbf{\(inlines(Array(s.children)))}"
            // 파서는 한 문단에 `~`가 둘 있으면 그 사이를 취소선으로 읽는다. 문제의 글에서 `~`는 범위(`pkt2~5`, `0~7`)라서
            // 물결표를 되살린다. 되살리지 않으면 `pkt25`, `07`로 찍힌다.
            case let s as Strikethrough:
                return "\\textasciitilde{}" + inlines(Array(s.children)) + "\\textasciitilde{}"
            // 증명은 문단 안의 줄 끝을 띄어쓰기로 잇는다. 문제로 찍는 글에서는 줄바꿈이다(`keepsLineEnds`).
            case is SoftBreak:
                return keepsLineEnds ? MarkdownTeX.lineBreak : " "
            case is LineBreak:
                return MarkdownTeX.lineBreak
            case let image as Image:
                return figure(image.source ?? "")
            case is InlineHTML:
                return ""
            default:
                return inlines(Array(node.children))
            }
        }

        // 굽은 따옴표를 TeX의 따옴표 표기로 바꾼다. 파서가 곧은 따옴표를 굽은 따옴표 글자로 바꾸는데, 문제집의 한글 조판은 그 글자를
        // 전각 문장부호로 보고 뒤를 띄워서 `router's`가 `router’ s`로 찍힌다. TeX 표기로 두면 영문 글꼴의 따옴표로 찍히고, 여는
        // 따옴표와 닫는 따옴표도 구분된다. 따옴표가 이어지면 `{}`로 끊는다. 끊지 않으면 TeX이 ``` ` ``` 셋을 엉뚱하게 묶는다.
        static func quoted(_ text: String) -> String {
            let marks: [Character: String] = ["\u{2018}": "`", "\u{2019}": "'", "\u{201C}": "``", "\u{201D}": "''"]
            var out = ""
            var afterMark = false
            for c in text {
                guard let mark = marks[c] else {
                    out.append(c)
                    afterMark = c == "`" || c == "'"
                    continue
                }
                out += (afterMark ? "{}" : "") + mark
                afterMark = true
            }
            return out
        }

        // 위키 링크는 보이는 이름만 남기고 각주 표시는 뺀다. 문제집 PDF에는 링크와 각주가 갈 곳이 없다.
        static func plain(_ text: String) -> String {
            let linked = text.replacing(WikiLink.pattern) { m in
                if m.1 == "!" { return "" }
                if let alias = m.5.map({ String($0).trimmingCharacters(in: .whitespaces) }), !alias.isEmpty { return alias }
                return (WikiLink(m).target as NSString).lastPathComponent
            }
            return linked.replacing(/\[\^[^\]\s]+\]/, with: "")
        }
    }
}
