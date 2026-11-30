import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

struct ProblemCollectionTests {
    let device = UUID()
    let now = Date(timeIntervalSince1970: 1_790_000_000)

    func set(_ title: String, _ problems: [Problem], groups: [ProblemGroup] = []) -> ProblemSet {
        ProblemSet(device: device, at: now, title: title, problems: problems, groups: groups)
    }

    // 문제지: 1, 지문 2(2a, 2b), 3. 지문의 그림은 2쪽에 있다.
    var midterm: ProblemSet {
        let figure = ProblemRegion(page: 2, x: 0.2, y: 0.3, width: 0.5, height: 0.25)
        return set(
            "Midterm",
            [
                Problem(number: "1", points: 10, text: "Is $K_{3,3}$ planar?", format: .trueFalse),
                Problem(number: "2a", parent: "2", text: "State Hall's theorem.", format: .written, size: .half),
                Problem(number: "2b", parent: "2", text: "Decide whether $G$ has a perfect matching.", format: .written),
                Problem(number: "3", points: 2.5, text: "Find $\\chi(P)$.", format: .short, answer: "3", solution: "$P$ has an odd cycle."),
            ], groups: [ProblemGroup(number: "2", text: "Let $G$ be the graph below.", figures: figure.map { [$0] } ?? [])])
    }

    @Test func sectionsKeepTheSheetOrderAndPutAStemOnceBeforeItsPickedChildren() {
        let m = midterm, hw = set("HW 1", [Problem(number: "1", text: "x")])
        let ids = m.problems.map(\.id)
        // 고른 차례가 섞여 있어도 문제지의 차례로 둔다.
        let sections = ProblemCollection.sections(sets: [m, hw], picked: [ids[3], ids[2], ids[1]])
        #expect(sections.map(\.title) == ["Midterm"])
        #expect(sections[0].items.map(Self.label) == ["stem 2", "2a", "2b", "3"])

        // 지문의 소문제를 하나도 고르지 않으면 지문도 빠진다.
        let without = ProblemCollection.sections(sets: [m, hw], picked: [ids[0], ids[3], hw.problems[0].id])
        #expect(without.map { $0.items.map(Self.label) } == [["1", "3"], ["1"]])
    }

    // 고른 문제는 모두 한 번씩, 문제지의 풀기 차례(`ProblemTree.questions`)대로 들어가고, 지문은 그 소문제 바로 앞에 한 번 들어간다.
    @Test func everyPickedProblemAppearsOnceInSheetOrder() async {
        let m = midterm
        await propertyCheck(input: Gen.int(in: 0...15)) { mask in
            let picked = Set(m.problems.indices.filter { mask & (1 << $0) != 0 }.map { m.problems[$0].id })
            let items = ProblemCollection.sections(sets: [m], picked: picked).flatMap(\.items)
            let problems = items.compactMap { if case .problem(let p) = $0 { p.id } else { nil } }
            #expect(problems == ProblemTree(m).questions.map(\.id).filter(picked.contains))
            for (i, item) in items.enumerated() {
                guard case .stem(let g) = item else { continue }
                guard case .problem(let next) = items[safe: i + 1] else {
                    Issue.record("지문 뒤에 문제가 없다")
                    continue
                }
                #expect(next.parent == g.number)
                #expect(items.filter { if case .stem(let s) = $0 { s.id == g.id } else { false } }.count == 1)
            }
        }
    }

    @Test func theProblemsDocumentFollowsTheCollectionFormat() throws {
        let m = midterm
        let collection = ProblemCollection(
            course: "EC4207 Graph Theory", term: "Fall 2026", author: "Kim",
            sections: ProblemCollection.sections(sets: [m], picked: Set(m.problems.map(\.id)), sheets: [m.id: "sheet-1.pdf"]))
        let tex = collection.problemsTeX
        #expect(tex.contains("\\problemset{Midterm}{Midterm}{}"))
        // 크기를 정하지 않은 문제는 형식과 풀이 분량으로 고른다. 참·거짓은 글의 높이만 쓰고 칠할 네모가 붙는다. 풀이가 없는 서술은
        // 한 쪽이고, 단답은 한두 줄 자리가 남는 작은 칸이다. 정한 크기가 이긴다.
        #expect(tex.contains("\\prob[fit]{Midterm \\,--\\, Problem 1}{(10pt)}{%\nIs $K_{3,3}$ planar?\n\\tfboxes\n}"))
        #expect(tex.contains("\\prob[half]{Midterm \\,--\\, Problem 2a}{}"))
        #expect(tex.contains("\\prob[full]{Midterm \\,--\\, Problem 2b}{}"))
        #expect(tex.contains("\\prob[0.150]{Midterm \\,--\\, Problem 3}{(2.5pt)}"))
        // 풀이집의 회색 상자는 답을 쓰는 곳이 아니라서 네모를 붙이지 않는다.
        #expect(!collection.solutionsTeX.contains("\\tfboxes"))
        #expect(
            tex.contains(
                "\\stem{Midterm}{Problem 2}{%\nLet $G$ be the graph below.\n\n\\sheetfigure{sheet-1.pdf}{2}{0.1900}{0.2900}{0.5200}{0.2700}\n}"
            ))
        #expect(tex.components(separatedBy: "\\stem{Midterm}").count == 2)
        let stem = try #require(tex.range(of: "\\stem{Midterm}")), first = try #require(tex.range(of: "Problem 2a}"))
        #expect(stem.lowerBound < first.lowerBound)
        #expect(tex.contains("{\\small Fall 2026 \\quad Kim}"))
        #expect(tex.contains("EC4207 Graph Theory \\,--\\, Problem Collection"))
        #expect(tex.hasSuffix("\\end{document}\n"))
    }

    // 칸이 글보다 작으면 다음 문제가 글 위에 겹쳐 찍힌다. 지문이 길어 칸 높이가 음수가 될 때와 문제 글이 칸보다 길 때다. 틀이 글의
    // 높이와 쪽의 남은 자리를 재서 칸을 키우거나 쪽을 넘긴다.
    @Test func aBoxIsNeverSmallerThanWhatItHolds() {
        let m = midterm
        let tex = ProblemCollection(
            course: "EC4207", term: nil, author: nil,
            sections: ProblemCollection.sections(sets: [m], picked: Set(m.problems.map(\.id)), sheets: [:])
        ).problemsTeX
        #expect(tex.contains("\\setlength{\\minprobheight}{0.23\\textheight}"))
        // 지문 아래의 반 쪽 이상인 칸에서 지문 높이를 빼고 남는 것이 모자라면 쪽의 남은 자리를 쓰고, 그것도 모자라면 쪽을 넘긴다.
        // 이름으로 정한 half뿐 아니라 수로 정한 칸(풀이 길이로 고른 0.465 이상)도 뺀다. 빼지 않으면 지문과 반 쪽 둘이 한 쪽에 들지
        // 않는다.
        #expect(tex.contains("\\ifx\\tmpsize\\tmphalf \\stemchargedtrue\\fi"))
        #expect(tex.contains("\\ifprobnamed\\else\\ifdim\\tmpsize\\textheight<0.465\\textheight\\else \\stemchargedtrue\\fi\\fi"))
        #expect(
            tex.contains(
                "\\ifstemcharged\n      \\addtolength{\\probheight}{-\\stemroom}%\n      \\ifdim\\probheight<\\probfloor \\let\\tmpsize\\tmpfull\\fi"
            ))
        // 틀의 0.465는 풀이 길이로 고른 반 쪽 칸(`ProblemSize.halfShare`)과 같은 값이어야 한다.
        #expect(
            ProblemSize.fallback(for: .written, solution: Array(repeating: "한 줄입니다.", count: 12).joined(separator: "\n"), halfLines: 12)
                == .share(0.465))
        #expect(
            tex.contains(
                "\\ifdim\\dimexpr\\pagelimit-\\pageused-\\probahead\\relax<\\probfloor\n    \\probflushahead\\newprobpage\\probaheadnow\\fi"
            ))
        // 글의 높이를 먼저 잰다. 어느 크기든 칸은 글보다 작지 않고, 비율로 정한 칸에 쓸 자리가 남지 않으면 한 단계 큰 칸이 된다.
        #expect(tex.contains("\\setlength{\\probneed}{\\dimexpr\\ht\\probbox+\\dp\\probbox\\relax}"))
        #expect(tex.contains("\\ifdim\\probheight<\\dimexpr\\probneed+\\probreserve\\relax \\let\\tmpsize\\tmpfull\\fi\\fi"))
        #expect(tex.contains("\\ifdim\\probheight<\\probneed \\setlength{\\probheight}{\\probneed}\\fi}"))
    }

    // 한 쪽의 칸을 같은 크기로 맞추지 않는다. 칸마다 제 높이를 쪽에 쓴 높이에 더하고, 넘치면 다음 쪽으로 넘긴다. 이름이 아닌 크기는
    // 쪽 높이에 대한 칸의 비율이다. 묶음의 제목과 지문은 첫 문제와 함께 놓는다. 그래서 묶음이 새 쪽에서 시작하지 않는다.
    @Test func boxesOfTheirOwnHeightsFillAPageInOrder() {
        let m = midterm
        let tex = ProblemCollection(
            course: "EC4207", term: nil, author: nil,
            sections: ProblemCollection.sections(sets: [m], picked: Set(m.problems.map(\.id)), sheets: [:])
        ).problemsTeX
        #expect(tex.contains("\\ifprobnamed\\else \\setprobwant{\\tmpsize}%"))
        #expect(tex.contains("\\global\\advance\\pageused by \\dimexpr\\probheight+\\probgap+1pt\\relax"))
        // 새 쪽으로 넘긴 뒤에도 지문의 높이를 반 쪽 칸에서 다시 뺀다(`\probwantnow`). 빼지 않으면 지문과 반 쪽 둘이 한 쪽에 들지 않는다.
        #expect(
            tex.contains(
                "\\ifdim\\dimexpr\\pageused+\\probahead+\\probheight\\relax>\\pagelimit\n        \\newprobpage\\probaheadnow\\probwantnow\\probcap\\fi"
            ))
        #expect(tex.contains("\\newcommand{\\probwantnow}{%\n  \\probwantfor\n  \\ifdim\\stemroom>0pt\n    \\stemchargedfalse"))
        #expect(tex.contains("\\setlength{\\probahead}{\\dimexpr\\titleroom+\\stemroom\\relax}"))
        #expect(tex.contains("\\ifprobstarted\\else\\clearpage\\global\\probstartedtrue\\global\\pageused=0pt\\fi"))
        #expect(tex.contains("\\probplace\\probflushahead"))
        // 쓸 자리가 없는 칸은 글 아래의 선을 찍지 않는다. 찍으면 붙어 있는 다음 문제의 윗선과 두 줄이 된다.
        #expect(tex.contains("\\ifdim\\dimexpr\\probheight-\\probneed\\relax<5mm \\probruledfalse\\fi"))
        #expect(!tex.contains("firstonpage") && !tex.contains("\\clearpage\\markboth"))
    }

    // 문제지 PDF가 없는 묶음(Claude가 쓴 문제)은 그림 없이 넣는다. 그림을 다시 그리지 않는다.
    @Test func withoutASheetFiguresAreLeftOut() {
        let m = midterm
        let tex = ProblemCollection(course: "C", sections: ProblemCollection.sections(sets: [m], picked: Set(m.problems.map(\.id))))
            .problemsTeX
        #expect(!tex.contains("\\sheetfigure{sheet"))
        #expect(tex.contains("Let $G$ be the graph below.\n}"))
    }

    @Test func theCoverLeavesOutAnEmptyNameAndEscapesTitles() {
        let s = set("HW #1 & 2", [Problem(number: "1_a", text: "$x$")])
        let tex = ProblemCollection(
            course: "MA1001 50% 미적분", term: nil, author: "  ", sections: ProblemCollection.sections(sets: [s], picked: [s.problems[0].id])
        )
        .problemsTeX
        let cover = tex.firstRange(of: "\\begin{center}").map { tex[$0.upperBound...] }?.split(separator: "\\end{center}").first ?? ""
        #expect(!cover.contains("\\quad") && !cover.isEmpty)
        #expect(tex.contains("{\\LARGE\\bfseries MA1001 50\\% 미적분}"))
        #expect(tex.contains("\\problemset{HW \\#1 \\& 2}{HW \\#1 \\& 2}{}"))
        #expect(tex.contains("{HW \\#1 \\& 2 \\,--\\, Problem 1\\_a}"))
    }

    // 정리의 이름에 든 수식은 수식으로 찍고 밖의 글자만 바꾼다. 짝이 맞지 않는 `$`와 중괄호가 깨진 수식은 글자다. 그대로 넣으면
    // 컴파일되지 않는다.
    @Test func mathInAProblemsNameStaysMath() {
        let s = set(
            "Final 02",
            [
                Problem(number: "Proposition 2 A Stalled $S$ Violates Hall's Condition & $|N(S)| < |S_{k}|$", text: "x"),
                Problem(number: "Lemma 1 Costs $5 & up", text: "y"),
                Problem(number: "Lemma 2 Broken $x_{1$ Braces", text: "z"),
                Problem(number: "Lemma 3 Swapped $}x{$ Braces", text: "w"),
                Problem(number: "Lemma 4 Half $50%$", text: "v"),
                Problem(number: "Lemma 5 Set $\\{a\\}$", text: "u"),
            ])
        let collection = ProblemCollection(course: "C", sections: ProblemCollection.sections(sets: [s], picked: Set(s.problems.map(\.id))))
        for tex in [collection.problemsTeX, collection.solutionsTeX] {
            #expect(
                tex.contains("{Final 02 \\,--\\, Problem Proposition 2 A Stalled $S$ Violates Hall's Condition \\& $|N(S)| < |S_{k}|$}"))
            #expect(tex.contains("{Final 02 \\,--\\, Problem Lemma 1 Costs \\$5 \\& up}"))
            #expect(tex.contains("{Final 02 \\,--\\, Problem Lemma 2 Broken \\$x\\_\\{1\\$ Braces}"))
            #expect(tex.contains("{Final 02 \\,--\\, Problem Lemma 3 Swapped \\$\\}x\\{\\$ Braces}"))
            #expect(tex.contains("{Final 02 \\,--\\, Problem Lemma 4 Half \\$50\\%\\$}"))
            #expect(tex.contains("{Final 02 \\,--\\, Problem Lemma 5 Set $\\{a\\}$}"))
        }
    }

    // macOS의 파일 이름에서 온 제목은 한글이 자모로 풀려 있다(NFD). TeX이 자모를 따로 그리지 않게 모아서 쓴다.
    @Test func decomposedHangulIsComposed() {
        let title = "기말".decomposedStringWithCanonicalMapping
        let s = set(title, [Problem(number: "1", text: "x")])
        let tex = ProblemCollection(course: "C", sections: ProblemCollection.sections(sets: [s], picked: [s.problems[0].id])).problemsTeX
        #expect(tex.contains("\\problemset{기말}"))
        // Swift의 문자열 비교는 NFC와 NFD를 같게 보므로 풀린 자모(U+1100–U+11FF)가 남았는지 본다.
        #expect(!tex.unicodeScalars.contains { (0x1100...0x11FF).contains($0.value) })
    }

    @Test func theSolutionsDocumentPutsTheAnswerAndSolutionUnderTheStatement() {
        let m = midterm
        var noted = m.problems[1]
        noted.solutionPage = 4
        var withNote = m
        withNote.problems[1] = noted
        let tex = ProblemCollection(course: "C", sections: ProblemCollection.sections(sets: [withNote], picked: Set(m.problems.map(\.id))))
            .solutionsTeX
        #expect(
            tex.contains(
                "\\sol{Midterm \\,--\\, Problem 3}{(2.5pt)}{%\nFind $\\chi(P)$.\n}{%\n\\answer{3}\n\n\\method{}\n$P$ has an odd cycle.\n\n\\qedsym\n}"
            ))
        #expect(tex.contains("\\answer{거짓}") == false)
        #expect(tex.contains("See page 4 of the solution document."))
        #expect(
            tex.contains(
                "\\sol{Midterm \\,--\\, Problem 2b}{}{%\nDecide whether $G$ has a perfect matching.\n}{%\n{\\color{taggray}No answer or solution on file.}\n}"
            ))
        #expect(tex.contains("\\solstem{Midterm}{Problem 2}"))
        #expect(tex.contains("\\usepackage{amsmath,amssymb,amsthm,mathtools,enumitem,xcolor,fancyhdr,xparse,graphicx,needspace}"))
    }

    // 참·거짓의 정답 값은 한국어 데이터지만 풀이집은 영어로 쓴다.
    @Test func trueFalseAnswersReadInEnglish() {
        let s = set("Q", [Problem(number: "1", text: "$K_5$ is planar.", format: .trueFalse, answer: "거짓")])
        let tex = ProblemCollection(course: "C", sections: ProblemCollection.sections(sets: [s], picked: [s.problems[0].id])).solutionsTeX
        #expect(tex.contains("\\answer{False}"))
    }

    @Test func choicesAreListedUnderTheStatement() {
        let s = set("Q", [Problem(number: "1", text: "Pick one.", format: .choice, options: ["$K_4$", "$C_5$"])])
        let tex = ProblemCollection(course: "C", sections: ProblemCollection.sections(sets: [s], picked: [s.problems[0].id])).problemsTeX
        #expect(
            tex.contains(
                "Pick one.\n\n\\begin{enumerate}[label=(\\alph*),leftmargin=8mm,topsep=2mm,itemsep=1mm]\n\\item $K_4$\n\\item $C_5$\n\\end{enumerate}"
            ))
    }

    // 과제와 족보의 문제는 "<묶음> – Problem <번호>"로 찍는다. 노트의 정리는 번호 자리가 이름이고 묶음 이름이 노트의 제목이라,
    // 같은 꼴이면 절 제목을 문제마다 되풀이하고 "Problem Theorem 1"이 된다. 정리는 이름만 찍는다.
    @Test func aTheoremIsHeadedByItsNameAlone() {
        #expect(ProblemCollection.problemLabel(set: "HW03", number: "2b", named: false) == "HW03 \u{2013} Problem 2b")
        #expect(ProblemCollection.problemLabel(set: "Final 01 Matchings", number: "Theorem 3 Hall", named: true) == "Theorem 3 Hall")
        let theorem = Problem(number: "Theorem 3 Hall", text: "Statement.", solution: "Proof.")
        let collection = ProblemCollection(
            course: "C",
            sections: [ProblemCollection.Section(title: "Final 01 Matchings", named: true, items: [.problem(theorem)])])
        #expect(collection.problemsTeX.contains("\\prob[0.150]{Theorem 3 Hall}{}{%\nStatement.\n}"))
        #expect(collection.solutionsTeX.contains("\\sol{Theorem 3 Hall}{}{%\nStatement.\n}"))
        #expect(collection.problemsTeX.contains(#"\problemset{Final 01 Matchings}{Final 01 Matchings}{}"#))
        #expect(!collection.problemsTeX.contains("Problem Theorem") && !collection.solutionsTeX.contains("Problem Theorem"))
    }

    // 노트의 증명은 끝 표시(□, ■)를 직접 적는다. 풀이집의 끝 표시를 또 찍지 않는다.
    @Test func aProofThatEndsWithItsOwnMarkGetsNoSecondMark() {
        let marked = Problem(number: "1", text: "Q", solution: "\\begin{enumerate}\n\\item 끝입니다. $\\square$\n\\end{enumerate}")
        let plain = Problem(number: "2", text: "Q", solution: "Take the edges.")
        #expect(
            solutions(marked).contains("$\\square$\n\\end{enumerate}\n}") && !solutions(marked).contains("\\end{enumerate}\n\n\\qedsym"))
        #expect(solutions(plain).contains("Take the edges.\n\n\\qedsym\n}"))
    }

    func solutions(_ p: Problem, art: ProblemCollection.Art? = nil) -> String {
        ProblemCollection(
            course: "C", sections: [ProblemCollection.Section(title: "S", items: [.problem(p)])], art: art.map { [p.id: $0] } ?? [:]
        ).solutionsTeX
    }

    // 증명 안의 그림은 노트에 쓴 자리에 넣는다. 그리지 못한 그림의 자리는 지운다. 남기면 TeX이 모르는 명령이다.
    @Test func aProofsFiguresGoWhereTheNoteHasThem() {
        let first = NoteProofFigure.mark("assets/a.svg"), second = NoteProofFigure.mark("assets/b.svg")
        #expect(first == "\\notefigure{assets/a.svg}")
        let solution = "\(first)\n\n첫 단계입니다.\n\n\\begin{itemize}\n\\item 둘째 단계입니다.\n\n\(second)\n\\end{itemize}"
        #expect(NoteProofFigure.paths(in: solution) == ["assets/a.svg", "assets/b.svg"] && NoteProofFigure.paths(in: nil).isEmpty)
        let p = Problem(number: "Theorem 1", text: "Q", solution: solution)
        let art = ProblemCollection.Art(proof: ["assets/a.svg": "art-1.pdf", "assets/b.svg": "art-2.pdf"])
        let placed = solutions(p, art: art)
        #expect(placed.contains("\\method{}\n\\artfigure{art-1.pdf}\n\n첫 단계입니다."))
        #expect(placed.contains("\\item 둘째 단계입니다.\n\n\\artfigure{art-2.pdf}\n\\end{itemize}"))
        // 하나만 그렸으면 그것만 넣는다.
        let half = solutions(p, art: ProblemCollection.Art(proof: ["assets/b.svg": "art-2.pdf"]))
        #expect(half.contains("\\method{}\n첫 단계입니다.") && half.contains("\\artfigure{art-2.pdf}") && !half.contains("notefigure"))
        #expect(!solutions(p).contains("notefigure") && !solutions(p).contains("\\artfigure{art"))
        // 화면과 Claude에게 주는 글에서는 자리를 뺀다. 빈 줄이 겹치지 않는다.
        #expect(NoteProofFigure.stripped(solution) == "첫 단계입니다.\n\n\\begin{itemize}\n\\item 둘째 단계입니다.\n\n\\end{itemize}")
        #expect(NoteProofFigure.stripped("그림이 없는 글") == "그림이 없는 글")
        // 인자를 깨뜨리는 경로와 과목 폴더 밖의 주소는 자리를 남기지 않는다.
        for bad in ["", "a}b.svg", "a\\b.svg", "https://example.com/a.svg", "data:image/svg+xml,x"] {
            #expect(NoteProofFigure.mark(bad).isEmpty)
        }
    }

    @Test func theTermReadsInEnglish() {
        #expect(ProblemCollection.term(year: 2026, .fall) == "Fall 2026")
        #expect(ProblemCollection.term(year: 2027, .spring) == "Spring 2027")
        #expect(ProblemCollection.term(year: 2026, .credited) == nil)
    }

    // 크기는 정했을 때만 course.json에 쓴다. 크기가 생기기 전에 받은 문제의 파일이 바뀌지 않게 하려는 것이다.
    @Test func theSizeIsStoredOnlyWhenSet() throws {
        let plain = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(Problem(number: "1")))
        #expect(plain["size"] == nil)
        let sized = Problem(number: "1", size: .half)
        #expect(try JSONDecoder().decode(Problem.self, from: JSONEncoder().encode(sized)).size == .half)
        #expect(Problem(number: "1", format: .written).layoutBox() == .sized(.full))
        #expect(Problem(number: "1", format: .short).layoutBox() == .share(0.15))
        #expect(Problem(number: "1", format: .written, size: .half).layoutBox() == .sized(.half))
        #expect(ProblemSize.allCases.map(\.rawValue) == ["fit", "quarter", "third", "half", "full"])
    }

    // 풀이는 한국어라 풀이집의 줄 간격이 가장 넓다. 영어인 문제 글은 그보다 좁은 줄 간격 하나(`\problemleading`)로, 문제집의 지문과
    // 문제, 풀이집의 회색 상자에 똑같이 찍는다.
    @Test func theSolutionsBookletHasWiderLeadingThanTheProblems() {
        let p = Problem(number: "1", text: "Prove it.", solution: "증명합니다.")
        let collection = ProblemCollection(course: "C", sections: [ProblemCollection.Section(title: "HW", items: [.problem(p)])])
        #expect(collection.solutionsTeX.contains(#"\linespread{1.3}"#) && !collection.problemsTeX.contains(#"\linespread{1.3}"#))
        let leading = #"\newcommand{\problemleading}{\linespread{1.2}\selectfont\setlength{\parskip}{1mm}}"#
        #expect(collection.problemsTeX.contains(leading) && collection.solutionsTeX.contains(leading))
        #expect(collection.problemsTeX.contains(#"\par\vspace{2mm}{\problemleading #3\par}\vspace{3mm}}%"#))
        #expect(
            collection.problemsTeX.contains(
                #"{\problemleading #3\par}\vspace{3mm}\ifprobruled{\color{rulegray!50}\hrule height 0.2pt}\fi}"#))
        #expect(collection.solutionsTeX.contains(#"\problemleading{\bfseries #1 \,--\, #2}\par #3}}\par}"#))
        #expect(collection.solutionsTeX.contains(#"\problemleading{\bfseries #1}%"#))
        // 풀이용 그림이 다음 쪽으로 넘어가도 "Solution" 머리가 앞 쪽에 혼자 남지 않는다.
        #expect(collection.solutionsTeX.contains(#"\par\nobreak}"#))
    }

    // 풀이집의 한 줄은 영문 90자, 한글 45자다. 원문의 줄마다 따로 세고, 명령은 기호 하나, 환경의 테두리와 그림 자리는 0이다.
    @Test func theSolutionsLinesAreCountedPerSourceRow() {
        #expect(ProblemSize.solutionLines("") == 0)
        #expect(ProblemSize.solutionLines("Apply Hall's theorem.") == 1)
        #expect(ProblemSize.solutionLines(String(repeating: "a", count: 90)) == 1)
        #expect(ProblemSize.solutionLines(String(repeating: "a", count: 91)) == 2)
        #expect(ProblemSize.solutionLines(String(repeating: "가", count: 45)) == 1)
        #expect(ProblemSize.solutionLines(String(repeating: "가", count: 46)) == 2)
        // 문단 둘, 줄바꿈 하나, 목록의 항목 둘이다. 빈 줄과 `\begin`, `\end`만 있는 줄은 세지 않는다.
        let listed = "첫 문단입니다.\n\n둘째 줄 \\\\ 셋째 줄\n\\begin{enumerate}\n\\item 하나\n\\item 둘\n\\end{enumerate}"
        #expect(ProblemSize.solutionLines(listed) == 5)
        // 긴 명령도 기호 하나로 센다(`xxA `로 네 글자). 명령 이름의 글자 수로 세면 수식이 많은 짧은 풀이가 길게 나온다.
        #expect(ProblemSize.solutionLines(String(repeating: "$\\overline{\\mathcal{A}}$ ", count: 22)) == 1)
        #expect(ProblemSize.solutionLines("그림을 봅니다.\n\n\\notefigure{assets/hall.svg}\n\n따라서 성립합니다.") == 2)
    }

    // 크기를 정하지 않은 문제는 답에 필요한 만큼만 자리를 받는다. 서술의 칸은 풀이 줄 수에 비례하고, 기준 줄 수가 반 쪽 칸이다.
    // 풀이가 없으면 분량을 몰라 한 쪽을 준다. 참·거짓과 객관식은 쓸 자리가 없다.
    @Test func anUnsizedProblemTakesTheRoomItsAnswerNeeds() {
        let rows = { (n: Int) in Array(repeating: "한 줄입니다.", count: n).joined(separator: "\n") }
        #expect(ProblemSize.fallback(for: .written, solution: rows(12), halfLines: 12) == .share(0.465))
        #expect(ProblemSize.fallback(for: .written, solution: rows(6), halfLines: 12) == .share(0.465 / 2))
        #expect(ProblemSize.fallback(for: .written, solution: rows(24), halfLines: 12) == .share(0.93))
        #expect(ProblemSize.fallback(for: .written, solution: rows(25), halfLines: 12) == .sized(.full))
        // 한 줄짜리 풀이에도 두세 줄을 쓸 자리는 남는다.
        #expect(ProblemSize.fallback(for: .written, solution: rows(1), halfLines: 12) == .share(0.15))
        #expect(ProblemSize.fallback(for: .written, solution: nil, halfLines: 12) == .sized(.full))
        #expect(ProblemSize.fallback(for: .written, solution: "  \n", halfLines: 12) == .sized(.full))
        #expect(ProblemSize.fallback(for: .choice, solution: rows(40), halfLines: 12) == .sized(.fit))
        #expect(ProblemSize.fallback(for: .trueFalse, halfLines: 12) == .sized(.fit))
        #expect(ProblemSize.fallback(for: .short, solution: rows(40), halfLines: 12) == .share(0.15))
        #expect(SettingItem.studyHalfPageLines.int == 12 && StudySettings().halfPageLines == 12)
        // 정한 크기가 먼저다. 문제집은 설정의 줄 수로 자리를 고른다.
        let long = Problem(number: "1", text: "Prove it.", solution: rows(13))
        #expect(Problem(number: "2", solution: rows(40), size: .half).layoutBox(halfLines: 1) == .sized(.half))
        #expect(long.layoutBox(halfLines: 26) == .share(0.465 / 2) && long.layoutBox(halfLines: 6) == .sized(.full))
        let section = ProblemCollection.Section(title: "HW", items: [.problem(long)])
        #expect(ProblemCollection(course: "C", sections: [section]).problemsTeX.contains("\\prob[0.504]{HW \\,--\\, Problem 1}"))
        #expect(
            ProblemCollection(course: "C", sections: [section], halfLines: 20).problemsTeX.contains("\\prob[0.302]{HW \\,--\\, Problem 1}"))
    }

    // 풀이에 줄을 더해도 줄 수가 줄지 않고, 그 칸도 줄지 않는다. 한 쪽을 받는지는 줄 수와 기준의 비교로만 정해진다.
    @Test func addingToASolutionNeverShrinksIt() async {
        let pieces = [
            "증명합니다.", "$x \\le y$", "\\item 경우를 나눕니다.", "", "\\begin{align*}", "a &= b \\\\ c &= d", "\\end{align*}",
            String(repeating: "길", count: 60),
        ]
        await propertyCheck(input: Gen.int(in: 0...7).array(of: 0...20), Gen.int(in: 0...7), Gen.int(in: 1...40)) { picks, extra, limit in
            let rows = picks.map { pieces[$0] }
            let (short, long) = (rows.joined(separator: "\n"), (rows + [pieces[extra]]).joined(separator: "\n"))
            let lines = ProblemSize.solutionLines(short)
            #expect(lines <= ProblemSize.solutionLines(long))
            let (box, grown) = (
                ProblemSize.fallback(for: .written, solution: short, halfLines: limit),
                ProblemSize.fallback(for: .written, solution: long, halfLines: limit)
            )
            #expect((box == .sized(.full)) == (lines == 0 || lines > 2 * limit))
            if case .share(let share) = box, case .share(let more) = grown { #expect(share <= more && share >= 0.15 && more <= 0.93) }
            if case .share = box { #expect(grown != .sized(.fit)) }
        }
    }

    static func label(_ item: ProblemCollection.Item) -> String {
        switch item {
        case .stem(let g): "stem " + g.number
        case .problem(let p): p.number
        }
    }
}

extension Array {
    fileprivate subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
