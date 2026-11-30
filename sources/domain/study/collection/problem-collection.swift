import Foundation

// 고른 문제로 만드는 문제집과 풀이집 두 권이다. 모양은 사용자가 시험 대비로 쓰던 문제집을 따른다(#577). 문제집은 문제마다
// "Attempt" 칸과 풀이 자리를 두고, 풀이집은 같은 문제를 같은 차례로 두어 회색 상자의 문제 아래에 답과 풀이를 둔다.
public struct ProblemCollection: Sendable, Equatable {
    public enum Item: Sendable, Equatable {
        // 소문제들이 함께 보는 지문이다. 그 소문제들 앞에 한 번 둔다.
        case stem(ProblemGroup)
        case problem(Problem)
    }

    // 문제 묶음 하나다. 묶음마다 새 쪽을 연다.
    public struct Section: Sendable, Equatable {
        public var title: String
        // 문제의 번호 자리가 이름인 묶음이다(노트의 정리, "Theorem 1 Hall"). 칸 머리에 이름만 찍는다(`problemLabel`).
        public var named: Bool
        // 그림을 잘라 올 문제지 PDF의 파일 이름이다. 빌드 폴더 안에서의 이름이고, 없으면 그림 없이 넣는다.
        public var sheet: String?
        public var items: [Item]

        public init(title: String, named: Bool = false, sheet: String? = nil, items: [Item]) {
            self.title = title
            self.named = named
            self.sheet = sheet
            self.items = items
        }
    }

    // 다시 그린 그림의 빌드 폴더 안 PDF 이름이다. 문제나 지문의 ID마다 있고, 그림이 있으면 문제지에서 자른 그림 대신 넣는다.
    public struct Art: Sendable, Equatable {
        public var figure: String?
        // 답을 그림 위에 그린 풀이용 그림이다. 풀이집의 풀이 앞에 둔다.
        public var solution: String?
        // 풀이의 그림 자리(`NoteProofFigure`)에 넣을 그림이다. 노트에 쓴 경로마다 있고, 없는 자리는 그림 없이 찍는다.
        public var proof: [String: String]

        public init(figure: String? = nil, solution: String? = nil, proof: [String: String] = [:]) {
            self.figure = figure
            self.solution = solution
            self.proof = proof
        }
    }

    // 표지와 머리말에 쓰는 과목 이름이다("EC4207 Graph Theory", `courseName`).
    public var course: String
    public var term: String?
    // 표지의 이름이다. 비어 있으면 표지에서 뺀다.
    public var author: String?
    // 정리 노트의 문제집이면 표지에 그 노트와 종류를 적는다("Final 02 Hall's Theorem – Proofs", `label`). 과목의 연습 문제집에는
    // 없다.
    public var label: String?
    public var sections: [Section]
    public var art: [UUID: Art]
    // 크기를 정하지 않은 서술형 문제에 반 쪽 칸을 주는 풀이 분량이다(`ProblemSize.fallback`).
    public var halfLines: Int

    public init(
        course: String, term: String? = nil, author: String? = nil, label: String? = nil, sections: [Section], art: [UUID: Art] = [:],
        halfLines: Int = SettingItem.studyHalfPageLines.int
    ) {
        self.course = course
        self.term = term
        self.author = author
        self.label = label
        self.sections = sections
        self.art = art
        self.halfLines = halfLines
    }

    public var problemCount: Int {
        sections.reduce(0) { n, s in n + s.items.count { if case .problem = $0 { true } else { false } } }
    }

    // 문제집에 찍는 과목 이름이다. 과목 코드에 영어 이름을 붙이고, 영어 이름이 없는 과목은 코드만 찍는다. 문제집의 머리와 문제는
    // 영어라서(#577) 한국어 과목 이름은 찍지 않는다.
    public static func courseName(code: String, english: String) -> String {
        let english = english.trimmingCharacters(in: .whitespacesAndNewlines)
        return english.isEmpty ? code : "\(code) \(english)"
    }

    // 정리 노트의 문제집 표지에 적는 줄이다. 노트의 영어 제목과 종류의 낱말("Proofs", "Problems")이고, 영어 제목이 없으면 낱말만
    // 적는다. 노트의 한국어 제목은 찍지 않는다.
    public static func label(note english: String?, word: String) -> String {
        english.map { "\($0) \u{2013} \(word)" } ?? word
    }

    // 칸 머리와 목차에 찍는 문제의 이름표다. 과제와 족보의 문제는 "<묶음> – Problem <번호>"이고, 사용자가 쓰던 문제집의 꼴이다.
    // 노트의 정리(`named`)는 번호 자리가 이름이고("Theorem 1 Hall") 묶음 이름이 노트의 제목이다. 같은 꼴로 찍으면 바로 위의 절
    // 제목과 쪽 머리말을 문제마다 되풀이하고 "Problem Theorem 1"이 되므로 이름만 찍는다. 채점 요청의 이름표도 이 글이다
    // (`CollectionProblem.label`). Claude가 칸 머리로 풀이를 찾기 때문이다.
    public static func problemLabel(set: String, number: String, named: Bool, dash: String = "\u{2013}") -> String {
        named ? number : "\(set) \(dash) Problem \(number)"  // strings: data, 문제집 PDF의 칸 머리
    }

    // 묶음마다 고른 문제를 문제지의 차례(`ProblemTree`)로 두고, 지문은 고른 소문제가 있을 때만 그 앞에 한 번 둔다. 묶음의 차례는
    // `sets`의 차례다. 고른 문제가 없는 묶음은 뺀다. `sheets`는 묶음 ID마다 빌드 폴더에 둔 문제지 PDF의 이름이다. 노트의 정리는
    // 옮긴 영어 이름과 글로 두고(`ProblemSet.printed`), 그 묶음의 이름은 `notes`에서 찾은 노트의 영어 제목이다
    // (`ProblemSet.printedTitle`). 영어 제목이 없는 노트의 묶음은 이름을 비워, 노트의 한국어 제목이 찍히지 않게 한다.
    public static func sections(
        sets: [ProblemSet], picked: Set<UUID>, sheets: [UUID: String] = [:], notes: [NoteEntry] = []
    ) -> [Section] {
        sets.compactMap { set in
            func walk(_ nodes: [ProblemTree.Node]) -> [Item] {
                nodes.flatMap { node -> [Item] in
                    let below = walk(node.children)
                    switch node.item {
                    case .group(let g): return below.isEmpty ? [] : [.stem(g)] + below
                    case .problem(let p): return (picked.contains(p.id) ? [.problem(set.printed(p))] : []) + below
                    }
                }
            }
            let items = walk(ProblemTree(set).roots)
            let title = set.printedTitle(notes: notes) ?? ""
            return items.isEmpty ? nil : Section(title: title, named: set.holdsEnglish, sheet: sheets[set.id], items: items)
        }
    }

    // 학기를 표지에 쓰는 말이다("Fall 2026"). 인정학기는 학기 이름이 없다.
    public static func term(year: Int, _ term: Term) -> String? {
        let name: String? =
            switch term {
            case .spring: "Spring"  // strings: data, 문제집 PDF의 학기
            case .summer: "Summer"  // strings: data, 문제집 PDF의 학기
            case .fall: "Fall"  // strings: data, 문제집 PDF의 학기
            case .winter: "Winter"  // strings: data, 문제집 PDF의 학기
            case .credited: nil
            }
        return name.map { "\($0) \(year)" }
    }

    public var problemsTeX: String {
        let body = sections.flatMap { section in
            [ProblemCollectionTeX.problemSet(section.title)]
                + section.items.map { item in
                    switch item {
                    case .stem(let g):
                        "\\stem{\(Self.escaped(section.title))}{\(Self.stemName(g))}{%\n\(body(g.text, g.figures, sheet: section.sheet, art: art[g.id]))}"
                    case .problem(let p):
                        "\\prob[\(p.layoutBox(halfLines: halfLines).argument)]{\(Self.label(p, in: section))}{\(Self.tag(p))}{%\n"
                            + statement(p, sheet: section.sheet, answerBoxes: true) + "}"
                    }
                }
        }
        return Self.document(
            ProblemCollectionTeX.problems(course: Self.escaped(course), cover: cover(ProblemCollectionTeX.problemsSubtitle)), body)
    }

    public var solutionsTeX: String {
        let body = sections.flatMap { section in
            [ProblemCollectionTeX.problemSet(section.title)]
                + section.items.map { item in
                    switch item {
                    case .stem(let g):
                        "\\solstem{\(Self.escaped(section.title))}{\(Self.stemName(g))}{%\n\(body(g.text, g.figures, sheet: section.sheet, art: art[g.id]))}"
                    case .problem(let p):
                        "\\sol{\(Self.label(p, in: section))}{\(Self.tag(p))}{%\n"
                            + statement(p, sheet: section.sheet) + "}{%\n" + Self.solution(p, art: art[p.id]) + "}"
                    }
                }
        }
        return Self.document(
            ProblemCollectionTeX.solutions(course: Self.escaped(course), cover: cover(ProblemCollectionTeX.solutionsSubtitle)), body)
    }

    // 묶음 제목은 파일 이름에서 오고, macOS의 파일 이름은 한글을 자모로 풀어 둔다(NFD). TeX은 푼 자모를 따로 그리므로 모은다.
    private static func document(_ head: String, _ body: [String]) -> String {
        (head + body.joined(separator: "\n\n") + "\n\n\\end{document}\n").precomposedStringWithCanonicalMapping
    }

    private func cover(_ subtitle: String) -> String {
        let line = [label, term, author].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            .map(Self.escaped).joined(separator: " \\quad ")
        return ProblemCollectionTeX.cover(title: Self.escaped(course), subtitle: subtitle, line: line.isEmpty ? nil : line)
    }

    // 문제의 글은 이미 LaTeX 본문이라 그대로 넣는다(#575). 사람이 적은 이름만 글자로 바꾼다.
    static func escaped(_ text: String) -> String { NoteTemplate.texEscaped(text) }

    private static func label(_ p: Problem, in section: Section) -> String {
        problemLabel(set: escaped(section.title), number: heading(p.number), named: section.named, dash: "\\,--\\,")
    }

    // 칸 머리의 번호 자리다. 정리의 이름에는 수식이 있어서("Proposition 2 A Stalled $S$ Violates Hall's Condition") `$…$` 안은
    // 그대로 두고 밖의 글자만 바꾼다. `$`의 짝이 맞지 않거나 수식을 그대로 넣을 수 없으면(`holdsAsMath`) 수식이 아니라 글자로
    // 보고 모두 바꾼다. 그대로 넣으면 이름이 매크로의 인자를 깨뜨려 문제집 전체가 컴파일되지 않는다.
    static func heading(_ text: String) -> String {
        let parts = text.split(separator: "$", omittingEmptySubsequences: false).map(String.init)
        let math = parts.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
        guard parts.count % 2 == 1, math.allSatisfy(holdsAsMath) else { return escaped(text) }
        return parts.enumerated().map { i, part in i % 2 == 0 ? escaped(part) : "$\(part)$" }.joined()
    }

    // 매크로의 인자 안에 수식으로 그대로 넣어도 되는 글이다. 중괄호는 수만 같아서는 안 되고 연 뒤에 닫아야 한다(`}x{`는 인자를
    // 끝낸다). `%`는 줄의 나머지를 주석으로 만들어 인자를 닫는 중괄호를 지우고, `#`과 `&`는 인자 안에서 오류다. `\`로 끝나면 닫는
    // `$`가 글자가 된다.
    private static func holdsAsMath(_ text: String) -> Bool {
        var depth = 0
        var escaping = false
        for c in text {
            if escaping {
                escaping = false
                continue
            }
            switch c {
            case "\\": escaping = true
            case "{": depth += 1
            case "}":
                depth -= 1
                if depth < 0 { return false }
            case "%", "#", "&": return false
            default: break
            }
        }
        return depth == 0 && !escaping
    }

    // 제목이 없는 지문은 문제 번호처럼 부른다("Problem 2"). 지문의 번호는 소문제들이 상위로 가리키는 문제 번호이기 때문이다.
    static func stemName(_ g: ProblemGroup) -> String {
        let title = (g.title ?? "").trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? "Problem " + escaped(g.number) : escaped(title)  // strings: data, 문제집 PDF의 지문 머리
    }

    // 배점이 있으면 칸 머리에 적는다("(15pt)").
    static func tag(_ p: Problem) -> String {
        guard let points = p.points, points > 0 else { return "" }
        let n = points.rounded() == points ? String(Int(points)) : String(points)
        return "(\(n)pt)"  // strings: data, 문제집 PDF의 배점 표시
    }

    // `answerBoxes`는 문제집에서만 켠다. 참·거짓 문제에 칠할 네모를 붙인다. 풀이집의 회색 상자는 답을 쓰는 곳이 아니다.
    func statement(_ p: Problem, sheet: String?, answerBoxes: Bool = false) -> String {
        var parts = [p.text.trimmingCharacters(in: .whitespacesAndNewlines)]
        if p.format == .choice, !p.options.isEmpty {
            parts.append(
                (["\\begin{enumerate}[label=(\\alph*),leftmargin=8mm,topsep=2mm,itemsep=1mm]"]
                    + p.options.map { "\\item " + $0 } + ["\\end{enumerate}"]).joined(separator: "\n"))
        }
        var text = body(parts.joined(separator: "\n\n"), p.figures, sheet: sheet, art: art[p.id])
        if answerBoxes, p.format == .trueFalse { text += ProblemCollectionTeX.trueFalseBoxes + "\n" }
        return text
    }

    // 다시 그린 그림은 문제의 그림을 모두 한 장에 담으므로, 있으면 자른 그림을 넣지 않는다.
    func body(_ text: String, _ figures: [ProblemRegion], sheet: String?, art: Art?) -> String {
        var parts = [text.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }
        if let figure = art?.figure {
            parts.append(ProblemCollectionTeX.art(figure))
        } else if let sheet {
            parts += figures.map { ProblemCollectionTeX.figure(sheet, $0) }
        }
        return parts.joined(separator: "\n\n") + "\n"
    }

    static func solution(_ p: Problem, art: Art? = nil) -> String {
        let figure = art?.solution
        var parts: [String] = []
        if let answer = p.answer?.trimmingCharacters(in: .whitespacesAndNewlines), !answer.isEmpty {
            parts.append("\\answer{\(p.format == .trueFalse ? ProblemCollectionTeX.trueFalse(answer) : answer)}")
        }
        // 노트의 증명에 있던 그림을 쓴 자리에 넣는다. 그리지 못한 그림의 자리는 지운다. 남기면 TeX이 모르는 명령이다.
        let written = p.solution.map { NoteProofFigure.placing(in: $0) { path in art?.proof[path].map(ProblemCollectionTeX.art) } }
        if let solution = written?.trimmingCharacters(in: .whitespacesAndNewlines), !solution.isEmpty {
            // 노트의 증명은 끝 표시(□, ■)를 직접 적는다. 풀이집의 끝 표시까지 찍으면 둘이 나란히 찍힌다.
            let marked = ["\\square", "\\blacksquare", "\\qed"].contains { solution.contains($0) }  // strings: data, LaTeX 명령
            parts.append(
                "\\method{}\n" + (figure.map { ProblemCollectionTeX.art($0) + "\n\n" } ?? "") + solution + (marked ? "" : "\n\n\\qedsym"))
        } else if let page = p.solutionPage {
            parts += (figure.map { [ProblemCollectionTeX.art($0)] } ?? []) + [ProblemCollectionTeX.solutionPage(page)]
        } else if let figure {
            parts.append(ProblemCollectionTeX.art(figure))
        }
        return (parts.isEmpty ? [ProblemCollectionTeX.noSolution] : parts).joined(separator: "\n\n") + "\n"
    }
}
