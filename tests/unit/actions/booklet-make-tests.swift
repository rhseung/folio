import FolioActions
import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

// 정리 노트의 문제집은 노트와 종류마다 하나다(#577 "정리 노트의 문제집").
struct BookletMakeTests {
    static let course = ActionTests.graphTheory
    let device = UUID()
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let gist: GISTStore
    let unit = UUID(), other = UUID(), note = UUID(), homework = UUID()

    static let body = """
        # Hall의 정리

        > [!theorem] Hall의 정리 (교재 3.1.11)
        > 이분 그래프에 $X$를 모두 덮는 매칭이 있을 필요충분조건은 모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$인 것이다.

        ![Hall 조건](assets/hall.svg)

        1. $S$의 이웃이 $S$보다 적으면 $S$를 다 덮을 수 없다.

        > [!proof]
        > ![귀납 단계](assets/hall-proof.svg)
        >
        > $|X|$에 대한 **귀납법**으로 보인다.

        > [!corollary]
        > 모든 $k$-정규 이분 그래프에는 완전 매칭이 있다.
        """

    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
        try run(UnitAdd(id: unit, course: Self.course, title: "Hall의 정리 단원"))
        try run(UnitAdd(id: other, course: Self.course, title: "채색 단원"))
        // 새 노트의 수식 문법은 설정을 따른다. 이 노트의 수식은 TeX다.
        try ActionContext(gist: gist, device: device, now: now).editSettings { $0.newNoteMath = .latex }
        try run(NoteAdd(id: note, course: Self.course, title: "기말 02 Hall의 정리", kind: .unit, body: Self.body, units: [unit]))
        try run(
            ProblemSetAdd(
                id: homework, course: Self.course, title: "HW06", source: .assignment,
                problems: [
                    Problem(number: "1", text: "Find a maximum matching.", unitIds: [unit]),
                    Problem(number: "2", text: "Prove that $G$ has a perfect matching.", unitIds: [unit]),
                    Problem(number: "3", text: "Color the graph.", unitIds: [other]),
                ]))
    }

    @discardableResult
    func run(_ action: some Action, dryRun: Bool = false) throws -> ActionContext {
        let ctx = ActionContext(gist: gist, device: device, now: now, dryRun: dryRun)
        try action.run(ctx)
        return ctx
    }

    var store: CourseStore { get throws { try ActionContext(gist: gist, device: device).store(Self.course) } }
    func file() throws -> CourseFile { try ActionContext(gist: gist, device: device).file(Self.course) }

    func files(_ kind: ProblemKind) throws -> ProblemCollectionFiles {
        try BookletMake(course: Self.course, note: note, kind: kind).files(ActionContext(gist: gist, device: device, now: now))
    }

    // 앱이 화면 밖에서 빌드해 둔 PDF다.
    func built(_ text: String, of tex: URL) throws -> String {
        let folder = TexEngine.outputFolder(for: tex)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(UUID().uuidString).pdf")
        try Data(text.utf8).write(to: url)
        return url.path
    }

    @discardableResult
    func make(_ kind: ProblemKind, _ tag: String, sources: [BookletSource] = [], problems: [UUID] = []) throws -> ActionContext {
        let f = try files(kind)
        return try run(
            BookletMake(
                course: Self.course, note: note, kind: kind, sources: sources, problems: problems,
                pdf: try built("%PDF \(tag)", of: f.problemsTeX), solutionsPDF: try built("%PDF \(tag) solutions", of: f.solutionsTeX)))
    }

    // 노트에 쓴 정리의 이름이다. 제목이 한국어이고 출처가 붙어 있어서 문제집에는 영어 이름을 찍는다.
    static let hall = "Theorem 1 Hall의 정리 (교재 3.1.11)"

    static let english = [
        hall: (
            "Theorem 1 Hall's Theorem",
            "A bipartite graph has a matching that covers $X$ if and only if $|N(S)| \\ge |S|$ for every $S \\subseteq X$."
        ),
        "Corollary 1": ("Corollary 1", "Every $k$-regular bipartite graph has a perfect matching."),
    ]

    // 노트의 증명은 그림의 자리를 남기고 LaTeX 본문으로 읽는다.
    static let proof = "\\notefigure{assets/hall-proof.svg}\n\n$|X|$에 대한 \\textbf{귀납법}으로 보인다."

    // 노트의 정리를 묶음으로 쓰고 영어로 옮긴 이름과 글을 넣는다. 노트의 영어 제목도 넣는다. 앱에서는 문제집을 만들 때 Claude가
    // 옮긴다.
    func translate(_ names: [String] = [hall, "Corollary 1"], title: String? = "Final 02 Hall's Theorem") throws {
        try run(BookletTheorems(course: Self.course, note: note))
        if let title { try run(BookletTitle(course: Self.course, note: note, title: title)) }
        for name in names {
            guard let (english, text) = Self.english[name] else { continue }
            try run(
                ProblemEnglishWrite(
                    course: Self.course, set: NoteTheorem.setID(note: note), problem: NoteTheorem.problemID(note: note, name: name),
                    name: english, text: text))
        }
    }

    func refusal(_ make: () throws -> Void) -> String? {
        do { try make() } catch ActionError.rule(let reason) { return reason } catch { return "\(error)" }
        return nil
    }

    @Test func aProofBookletHoldsTheNotesTheoremsAndTheProofProblemsOfItsUnits() throws {
        try translate()
        let f = try files(.proof)
        #expect(f.problemsPath == "Study/EC4207-기말 02 Hall의 정리-Proofs.pdf")
        #expect(f.solutionsPath == "Study/EC4207-기말 02 Hall의 정리-Proofs-Solutions.pdf")
        #expect(f.answersFileName == "EC4207-기말 02 Hall의 정리-Proofs-Answers.pdf")
        // 빌드 폴더 안의 이름에는 공백과 한글이 없다.
        #expect(f.problemsTeX.lastPathComponent.allSatisfy { $0.isASCII && $0 != " " })
        // 정리가 맨 앞이고, 정리는 영어로 옮긴 이름과 글로 찍는다. 칸 머리는 정리의 이름뿐이고 과제의 문제는 묶음 이름과 번호다.
        // 절 제목과 표지에는 노트의 영어 제목을 찍는다. 파일 이름은 PDF에 찍는 글자가 아니라서 노트의 제목 그대로다.
        let tex = f.collection.problemsTeX
        let theorem = try #require(tex.range(of: #"\prob[0.150]{Theorem 1 Hall's Theorem}{}"#))
        let assigned = try #require(tex.range(of: #"{HW06 \,--\, Problem 2}{}"#))
        #expect(theorem.lowerBound < assigned.lowerBound && !tex.contains("Problem 1}") && !tex.contains("Problem 3}"))
        #expect(!tex.contains("Problem Theorem"))
        #expect(tex.contains("if and only if $|N(S)| \\ge |S|$ for every $S \\subseteq X$.") && !tex.contains("필요충분조건"))
        #expect(tex.contains("Every $k$-regular bipartite graph has a perfect matching.") && !tex.contains("완전 매칭이 있다"))
        #expect(tex.contains("Final 02 Hall's Theorem \u{2013} Proofs"))
        #expect(tex.contains(#"\problemset{Final 02 Hall's Theorem}{Final 02 Hall's Theorem}{}"#))
        // 풀이집의 풀이는 노트의 증명 그대로다. 문제집에는 증명이 없다. 그리지 못한 그림의 자리는 남기지 않는다.
        let answers = f.collection.solutionsTeX
        #expect(answers.contains("$|X|$에 대한 \\textbf{귀납법}으로 보인다.") && !tex.contains("귀납법"))
        #expect(answers.contains(#"\sol{Theorem 1 Hall's Theorem}{}"#) && !answers.contains("notefigure"))
        // 노트의 제목, 노트에 쓴 정리의 이름, 과목의 한국어 이름은 어디에도 찍지 않는다. 영어 이름이 없는 과목은 코드만 찍는다.
        for printed in [tex, answers] {
            #expect(!printed.contains("Hall의 정리") && !printed.contains("교재") && !printed.contains("그래프 이론"))
            #expect(printed.contains(#"{\LARGE\bfseries EC4207}"#) && printed.contains(#"EC4207 \,--\, "#))
        }
        #expect(f.collection.problemCount == 3 && f.untranslated.isEmpty && f.untitled.isEmpty)

        let ctx = try make(.proof, "proofs")
        let after = try file()
        let booklet = try #require(after.booklet(note: note, kind: .proof))
        #expect(ctx.made == booklet.id && booklet.id == Booklet.id(note: note, kind: .proof))
        let set = try #require(after.theoremSet(of: note))
        // 묶음과 문제의 이름은 노트에 쓴 그대로다. 앱과 목록은 이 이름을 보인다.
        #expect(set.title == "기말 02 Hall의 정리" && set.problems.map(\.number) == [Self.hall, "Corollary 1"])
        // 문제의 글과 풀이는 노트의 블록을 LaTeX 본문으로 옮긴 것 그대로이고, 영어 글은 그 옆에 있다.
        #expect(set.problems[0].text.contains("모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$인 것이다."))
        // 정리와 증명 사이에 그림과 설명이 있어도 그 증명이 풀이다. 증명 안의 그림은 자리를 남긴다.
        #expect(set.problems[0].solution == Self.proof && set.problems[1].solution == nil)
        #expect(set.problems.allSatisfy { $0.currentEnglish != nil })
        let hw = try #require(after.problemSets.first { $0.id == homework })
        #expect(booklet.problems == set.problems.map(\.id) + [hw.problems[1].id])
        #expect(booklet.sources == BookletSource.defaults)
        let problems = try #require(after.materials.first { $0.id == booklet.materialId })
        let solutions = try #require(after.materials.first { $0.id == booklet.solutionMaterialId })
        #expect(problems.path == f.problemsPath && problems.builtHash == problems.hash && solutions.solutionOf == problems.id)
        #expect(try store.readText(f.problemsPath) == "%PDF proofs" && after.violations.isEmpty)
    }

    @Test func aBookletGoesUnderItsExamAndEachPDFIsRebuiltWhereItWasMoved() throws {
        let exam = UUID()
        try run(ExamAdd(id: exam, course: Self.course, title: "기말고사"))
        try ActionContext(gist: gist, device: device, now: now).edit(Self.course) { f in
            let i = try #require(f.exams.firstIndex { $0.id == exam })
            f.exams[i].plan.append(ExamPlanItem(day: LocalDate(now, in: .current), target: .note(note, .solve)))
        }
        // 시험 계획에 문제풀이 단계를 둔 노트라서 그 시험의 폴더 이름 아래에 둔다. 증명 단계는 계획에 없어 Study 바로 아래다.
        #expect(try files(.solve).problemsPath == "Study/기말고사/EC4207-기말 02 Hall의 정리-Problems.pdf")
        #expect(try files(.proof).problemsPath == "Study/EC4207-기말 02 Hall의 정리-Proofs.pdf")
        try make(.solve, "first")
        #expect(try store.readText("Study/기말고사/EC4207-기말 02 Hall의 정리-Problems.pdf") == "%PDF first")

        let made = try #require(try file().booklet(note: note, kind: .solve))
        let first = "Study/기말고사/EC4207-기말 02 Hall의 정리-Problems"
        let moved = "Study/풀이/EC4207-기말 02 Hall의 정리-Problems-Solutions.pdf"
        try run(MaterialMove(course: Self.course, material: try #require(made.solutionMaterialId), to: moved))
        // 풀이집만 옮겼다. 문제집은 제자리에, 풀이집은 옮긴 곳에 다시 쓰고 처음 자리에 사본을 만들지 않는다.
        #expect(try files(.solve).problemsPath == first + ".pdf" && files(.solve).solutionsPath == moved)
        try make(.solve, "again")
        #expect(try store.readText(first + ".pdf") == "%PDF again" && store.readText(moved) == "%PDF again solutions")
        #expect(!FileManager.default.fileExists(atPath: try store.fileURL(first + "-Solutions.pdf").path))
        let after = try file()
        #expect(after.materials.count { $0.path.hasSuffix("-Problems-Solutions.pdf") } == 1)
        #expect(after.booklet(note: note, kind: .solve)?.solutionMaterialId == made.solutionMaterialId)
    }

    @Test func aSolveBookletIsAnotherBookletOfTheSameNote() throws {
        // 문제풀이 문제집은 노트의 정리를 묶음으로 쓰지 않고, 이미 쓴 묶음을 건드리지도 않는다.
        try make(.solve, "problems")
        #expect(try file().theoremSet(of: note) == nil)
        try translate()
        try make(.proof, "proofs")
        try make(.solve, "problems")
        let after = try file()
        #expect(after.theoremSet(of: note)?.problems.count == 2)
        let solve = try #require(after.booklet(note: note, kind: .solve))
        let hw = try #require(after.problemSets.first { $0.id == homework })
        #expect(after.booklets.count == 2 && solve.problems == [hw.problems[0].id])
        #expect(try store.readText("Study/EC4207-기말 02 Hall의 정리-Problems.pdf") == "%PDF problems")
        #expect(try store.readText("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf") == "%PDF proofs")
    }

    @Test func makingAgainChangesTheSameBookletAndItsPDF() throws {
        try translate()
        try make(.proof, "first")
        let first = try #require(try file().booklet(note: note, kind: .proof))
        let theorem = try #require(try file().theoremSet(of: note)?.problems.first)
        try make(.proof, "second", problems: [theorem.id])
        let after = try file()
        let second = try #require(after.booklet(note: note, kind: .proof))
        #expect(after.booklets.count == 1 && second.id == first.id && second.problems == [theorem.id])
        #expect(second.materialId == first.materialId && second.createdAt == first.createdAt)
        #expect(try store.readText("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf") == "%PDF second")
    }

    @Test func aProblemOutsideTheListOrAnEmptyListIsRefused() throws {
        let hw = try #require(try file().problemSets.first { $0.id == homework })
        // 다른 종류의 문제, 범위 밖 단원의 문제, 끈 재료의 문제는 넣을 수 없다.
        #expect(throws: ActionError.self) { try make(.proof, "kind", problems: [hw.problems[0].id]) }
        #expect(throws: ActionError.self) { try make(.solve, "scope", problems: [hw.problems[2].id]) }
        #expect(throws: ActionError.self) { try make(.solve, "source", sources: [.pastExam], problems: [hw.problems[0].id]) }
        #expect(throws: ActionError.self) { try make(.solve, "empty", sources: [.textbook]) }
        let after = try file()
        #expect(after.booklets.isEmpty && after.theoremSet(of: note) == nil)
    }

    @Test func aDryRunWritesNothing() throws {
        let ctx = try run(BookletMake(course: Self.course, note: note, kind: .solve), dryRun: true)
        #expect(ctx.changes.map(\.kind) == [.added, .added])
        let after = try file()
        #expect(after.booklets.isEmpty && after.theoremSet(of: note) == nil)
    }

    // 영어로 옮기지 않은 정리가 들어 있으면 만들지 않는다. 만들면 노트의 한국어 글이 PDF에 찍힌다(#577).
    @Test func aProofBookletWithAnUntranslatedTheoremIsRefused() throws {
        let hw = try #require(try file().problemSets.first { $0.id == homework })
        // dry-run도 같은 이유로 거절하고 어느 정리인지 알린다. 아무것도 쓰지 않는다.
        let dry = try #require(refusal { try run(BookletMake(course: Self.course, note: note, kind: .proof), dryRun: true) })
        #expect(dry.contains("정리 2개") && dry.contains("\(Self.hall), Corollary 1") && dry.contains("problem english"))
        #expect(refusal { try make(.proof, "korean") } == dry)
        // 앱과 명령이 PDF를 미리 빌드할 때도 같다.
        #expect(try files(.proof).untranslated.map(\.number) == [Self.hall, "Corollary 1"])
        #expect(refusal { _ = try files(.proof).build(at: now, calendar: .current) } == dry)
        var after = try file()
        #expect(after.booklets.isEmpty && after.theoremSet(of: note) == nil)
        #expect(after.materials.allSatisfy { !$0.path.hasSuffix("Proofs.pdf") })

        // 하나만 옮기면 남은 정리만 알린다.
        try translate([Self.hall])
        let one = try #require(refusal { try make(.proof, "korean") })
        #expect(one.contains("정리 1개") && one.contains("Corollary 1") && !one.contains("Theorem 1 Hall"))
        // 그 정리를 빼면 만들 수 있다.
        let theorem = NoteTheorem.problemID(note: note, name: Self.hall)
        try make(.proof, "without", problems: [theorem, hw.problems[1].id])
        #expect(try file().booklet(note: note, kind: .proof)?.problems == [theorem, hw.problems[1].id])
        #expect(try store.readText("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf") == "%PDF without")

        // 모두 옮기면 전부 넣어 만든다.
        try translate()
        try make(.proof, "all")
        #expect(try file().booklet(note: note, kind: .proof)?.problems.count == 3)

        // 증명만 고친 정리는 다시 옮기지 않는다. 풀이는 옮기지 않고 노트의 증명 그대로 찍는다.
        let proved = Self.body.replacingOccurrences(of: "귀납법", with: "강한 귀납법")
        try run(NoteWrite(course: Self.course, note: "Notes/기말 02 Hall의 정리.md", text: proved))
        try make(.proof, "all")
        #expect(try file().theoremSet(of: note)?.problems[0].solution?.contains("강한 귀납법") == true)

        // 노트에서 진술을 고치면 그 정리는 다시 옮겨야 한다. 옮기기 전에는 전에 만든 PDF가 그대로다.
        let edited = proved.replacingOccurrences(of: "모든 $S", with: "임의의 $S")
        try run(NoteWrite(course: Self.course, note: "Notes/기말 02 Hall의 정리.md", text: edited))
        let again = try #require(refusal { try make(.proof, "edited") })
        #expect(again.contains("정리 1개") && again.contains(Self.hall))
        #expect(try store.readText("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf") == "%PDF all")
        try translate()
        try make(.proof, "again")
        after = try file()
        #expect(after.theoremSet(of: note)?.problems[0].solution?.contains("강한 귀납법") == true)
        #expect(try store.readText("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf") == "%PDF again" && after.violations.isEmpty)
    }

    static let figure = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"/>"#

    func drawFigure() throws {
        try FileManager.default.createDirectory(at: try store.fileURL("Notes/assets"), withIntermediateDirectories: true)
        try store.writeText("Notes/assets/hall-proof.svg", text: Self.figure)
    }

    // 증명 안의 그림은 풀이집의 풀이에, 노트에 쓴 자리에 들어간다. SVG를 PDF로 그리는 일은 WebKit이 있는 쪽이 넣어 준
    // `drawsFigure`가 하고, 액션이 그것을 불러 그린다.
    @Test func aProofsFiguresArePlacedWhereTheNoteHasThem() throws {
        try translate()
        let theorem = NoteTheorem.problemID(note: note, name: Self.hall)
        let make = BookletMake(course: Self.course, note: note, kind: .proof)
        let ctx = ActionContext(gist: gist, device: device, now: now)
        // 그림 파일을 읽지 못하면 넣을 것이 없고, 그 자리는 그림 없이 찍는다.
        #expect(try ProblemCollectionFiles.proofFigures(store: store, file: file()).isEmpty)
        #expect(try !make.files(ctx).collection.solutionsTeX.contains("\\artfigure{art-"))

        try drawFigure()
        // 자리의 경로는 노트가 있는 폴더를 기준으로 읽는다. 정리와 증명 사이의 그림은 증명의 그림이 아니다.
        #expect(try ProblemCollectionFiles.proofFigures(store: store, file: file()) == [theorem: ["assets/hall-proof.svg": Self.figure]])
        #expect(try ProblemCollectionFiles.proofFigures(store: store, file: file(), sets: [homework]).isEmpty)

        var asked: [String] = []
        ctx.drawsFigure = { svg in
            asked.append(svg)
            return Data("%PDF figure".utf8)
        }
        let f = try make.files(ctx)
        #expect(asked == [Self.figure])
        let built = "art-\(theorem.uuidString)-proof-1.pdf"
        #expect(f.collection.solutionsTeX.contains("\\method{}\n\\artfigure{\(built)}\n\n$|X|$에 대한 \\textbf{귀납법}으로 보인다."))
        #expect(!f.collection.problemsTeX.contains("\\artfigure{art-") && !f.collection.solutionsTeX.contains("notefigure"))
        #expect(ctx.notes.isEmpty)
    }

    // 그릴 수 없는 곳에서 직접 빌드하면 그림이 빠진 문제집이 성공으로 보인다. 그래서 그림이 든 문제집은 dry-run에서도 만들지
    // 않고 알린다. 앱처럼 빌드해 둔 PDF를 넘기면 그림은 그 PDF에 있으므로 받는다.
    @Test func aBookletWithFiguresIsNotBuiltWhereTheyCannotBeDrawn() throws {
        try translate()
        try drawFigure()
        let make = BookletMake(course: Self.course, note: note, kind: .proof)
        for dryRun in [true, false] {
            let reason = try #require(refusal { try run(make, dryRun: dryRun) })
            #expect(reason.contains("그림이 1개") && reason.contains("그릴 수 없어서"), "\(reason)")
        }
        #expect(try file().booklets.isEmpty)
        #expect(try !FileManager.default.fileExists(atPath: store.fileURL("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf").path))

        let drawing = ActionContext(gist: gist, device: device, now: now, dryRun: true)
        drawing.drawsFigure = { _ in Data("%PDF figure".utf8) }
        // dry-run은 거절할지만 보고 그리지 않는다.
        let f = try make.files(drawing)
        #expect(!f.collection.solutionsTeX.contains("\\artfigure{art-"))
        try run(
            BookletMake(
                course: Self.course, note: note, kind: .proof, pdf: try built("%PDF app", of: f.problemsTeX),
                solutionsPDF: try built("%PDF app solutions", of: f.solutionsTeX)))
        #expect(try store.readText("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf") == "%PDF app")
    }

    // 하나씩 그리지 못한 그림은 빼고 어느 문제인지 남긴다. 그 자리는 그림 없이 찍는다.
    @Test func aFigureThatFailsToDrawIsLeftOutAndNamed() throws {
        try translate()
        try drawFigure()
        let ctx = ActionContext(gist: gist, device: device, now: now)
        ctx.drawsFigure = { _ in nil }
        let f = try BookletMake(course: Self.course, note: note, kind: .proof).files(ctx)
        #expect(!f.collection.solutionsTeX.contains("\\artfigure{art-"))
        #expect(ctx.notes.count == 1 && ctx.notes[0].contains("1개") && ctx.notes[0].contains("기말 02 Hall의 정리"), "\(ctx.notes)")
    }

    @Test func englishIsWrittenForTheNotesTheoremsOnly() throws {
        try run(BookletTheorems(course: Self.course, note: note))
        let set = NoteTheorem.setID(note: note)
        let theorem = NoteTheorem.problemID(note: note, name: Self.hall)
        let corollary = NoteTheorem.problemID(note: note, name: "Corollary 1")
        let name = "Theorem 1 Hall's Theorem"
        let hall = { (text: String, source: String?) in
            ProblemEnglishWrite(course: Self.course, set: set, problem: theorem, name: name, text: text, source: source)
        }
        // 빈 글은 받지 않는다.
        #expect(throws: ActionError.self) { try run(hall(" ", nil)) }
        // 이름도 옮겨야 한다. 빈 이름과 한글이 남은 이름은 받지 않고 무엇이 틀렸는지 알린다.
        for bad in ["", "Theorem 1 Hall의 정리"] {
            let reason = refusal {
                try run(
                    ProblemEnglishWrite(course: Self.course, set: set, problem: theorem, name: bad, text: "Statement."))
            }
            #expect(reason?.contains("--name") == true)
        }
        // 과제에서 뽑은 문제에는 영어 글을 두지 않는다. 그 문제의 글이 이미 문제집에 찍는 글이다.
        let hw = try #require(try file().problemSets.first { $0.id == homework })
        #expect(throws: ActionError.self) {
            try run(ProblemEnglishWrite(course: Self.course, set: homework, problem: hw.problems[0].id, name: "1", text: "Find it."))
        }
        #expect(try file().problemSets.flatMap(\.problems).allSatisfy { $0.english == nil })

        let ctx = try run(hall("Statement.", nil))
        #expect(!ctx.changes.isEmpty)
        try run(ProblemEnglishWrite(course: Self.course, set: set, problem: corollary, name: "Corollary 1", text: "Corollary."))
        let written = try #require(try file().theoremSet(of: note))
        // 증명이 있는 정리도 진술만 옮긴다. 풀이는 노트의 증명 그대로 찍는다.
        #expect(written.problems[0].english == ProblemEnglish(name: name, text: "Statement.", source: written.problems[0].englishSource))
        #expect(written.problems.allSatisfy { $0.currentEnglish != nil } && written.printed(written.problems[0]).solution == Self.proof)
        // 문제의 이름은 노트에 쓴 그대로이고, 영어 이름은 찍을 때만 쓴다.
        #expect(written.problems[0].number == Self.hall && written.printed(written.problems[0]).number == name)
        // 같은 글을 다시 쓰면 묶음이 바뀌지 않는다.
        try run(hall("Statement.", nil))
        #expect(try file().theoremSet(of: note) == written)
        // 옮기는 동안 블록이 바뀌었으면 옮긴 글은 예전 블록의 것으로 남아 쓰이지 않는다.
        try run(hall("Old.", "stale"))
        #expect(try file().theoremSet(of: note)?.problems[0].currentEnglish == nil)

        // 과목의 연습 문제집도 옮기지 않은 정리를 찍지 않는다.
        let collect = refusal { try run(ProblemCollectionBuild(course: Self.course, sets: [set]), dryRun: true) }
        #expect(collect?.contains(Self.hall) == true)
        try run(hall("Statement.", nil))
        // 정리를 모두 옮겨도 그 노트의 영어 제목이 없으면 만들지 않는다. 묶음의 이름인 노트의 제목이 절 제목과 칸 머리에 찍힌다.
        let untitled = refusal { try run(ProblemCollectionBuild(course: Self.course, sets: [set]), dryRun: true) }
        #expect(untitled?.contains("기말 02 Hall의 정리") == true && untitled?.contains("booklet title") == true)
        try run(BookletTitle(course: Self.course, note: note, title: "Final 02 Hall's Theorem"))
        #expect(try run(ProblemCollectionBuild(course: Self.course, sets: [set]), dryRun: true).changes.count == 2)

        // 노트를 고친 뒤에 바로 써도 묶음을 지금의 블록에 맞추고 그 블록을 옮긴 글로 적는다. 그러지 않으면 예전 블록의 해시가
        // 적혀, 문제집을 만들며 묶음을 맞춘 뒤에는 방금 쓴 글이 쓰이지 않는다.
        let edited = Self.body.replacingOccurrences(of: "모든 $S", with: "임의의 $S").replacingOccurrences(of: "귀납법", with: "강한 귀납법")
        try run(NoteWrite(course: Self.course, note: "Notes/기말 02 Hall의 정리.md", text: edited))
        try run(hall("Statement for any $S$.", nil))
        let synced = try #require(try file().theoremSet(of: note))
        #expect(synced.problems[0].text.contains("임의의") && synced.problems[0].solution?.contains("강한 귀납법") == true)
        #expect(synced.problems[0].currentEnglish?.text == "Statement for any $S$." && synced.problems[1].currentEnglish != nil)
        #expect(try files(.proof).untranslated.isEmpty)
    }

    // 노트의 제목도 문제집에 찍히므로 영어 제목이 있어야 한다. 정리가 든 문제집은 영어 제목이 없으면 만들지 않고, 정리가 없는
    // 문제집은 제목을 빼고 만든다.
    @Test func theNotesTitleIsPrintedInEnglishOrLeftOut() throws {
        // 문제풀이 문제집에는 노트의 정리가 없다. 영어 제목이 없어도 만들고, 표지에는 종류만 찍는다.
        var solve = try files(.solve)
        #expect(solve.untitled.isEmpty && solve.collection.label == "Problems")
        #expect(!solve.collection.problemsTeX.contains("Hall의") && !solve.collection.solutionsTeX.contains("Hall의"))
        try make(.solve, "untitled")
        #expect(try file().booklet(note: note, kind: .solve) != nil)

        // 증명 문제집은 정리를 모두 옮겨도 노트의 영어 제목이 없으면 dry-run에서도 만들지 않고, 넣는 명령을 알린다.
        try translate(title: nil)
        #expect(try files(.proof).untranslated.isEmpty && files(.proof).untitled.map(\.title) == ["기말 02 Hall의 정리"])
        let dry = try #require(refusal { try run(BookletMake(course: Self.course, note: note, kind: .proof), dryRun: true) })
        #expect(dry.contains("기말 02 Hall의 정리") && dry.contains("booklet title"))
        #expect(refusal { try make(.proof, "korean") } == dry)
        #expect(refusal { _ = try files(.proof).build(at: now, calendar: .current) } == dry)
        #expect(try file().booklet(note: note, kind: .proof) == nil)
        // 정리를 빼면 영어 제목 없이 만든다.
        let hw = try #require(try file().problemSets.first { $0.id == homework })
        try make(.proof, "without", problems: [hw.problems[1].id])
        #expect(try file().booklet(note: note, kind: .proof)?.problems == [hw.problems[1].id])

        // 빈 제목과 한글이 남은 제목은 받지 않는다.
        #expect(throws: ActionError.self) { try run(BookletTitle(course: Self.course, note: note, title: " ")) }
        #expect(throws: ActionError.self) { try run(BookletTitle(course: Self.course, note: note, title: "Final 02 Hall의 정리")) }
        #expect(try file().notes.first { $0.id == note }?.englishTitle == nil)

        let ctx = try run(BookletTitle(course: Self.course, note: note, title: "Final 02 Hall's Theorem"))
        #expect(!ctx.changes.isEmpty)
        let titled = try #require(try file().notes.first { $0.id == note })
        #expect(titled.englishTitle == NoteEnglishTitle(title: "Final 02 Hall's Theorem", source: "기말 02 Hall의 정리"))
        // 같은 제목을 다시 쓰면 노트가 바뀌지 않는다. 노트의 파일 이름과 제목은 그대로다.
        try run(BookletTitle(course: Self.course, note: note, title: "Final 02 Hall's Theorem"))
        #expect(try file().notes.first { $0.id == note } == titled && titled.title == "기말 02 Hall의 정리")
        try make(.proof, "titled")
        #expect(try file().booklet(note: note, kind: .proof)?.problems.count == 3)
        // 두 문제집이 같은 영어 제목을 읽는다.
        solve = try files(.solve)
        #expect(solve.collection.label == "Final 02 Hall's Theorem \u{2013} Problems")
        #expect(try files(.proof).collection.label == "Final 02 Hall's Theorem \u{2013} Proofs")
        #expect(solve.problemsPath == "Study/EC4207-기말 02 Hall의 정리-Problems.pdf")

        // 옮기는 사이 노트의 이름이 바뀌었으면 옮긴 제목은 예전 이름의 것으로 남아 쓰이지 않는다.
        try run(BookletTitle(course: Self.course, note: note, title: "Final 02 Matchings", source: "기말 02 매칭"))
        #expect(try files(.proof).untitled.count == 1 && files(.solve).collection.label == "Problems")
    }

    // 과목에 영어 이름이 있으면 과목 코드에 붙여 찍는다.
    @Test func theCourseIsPrintedByItsEnglishNameOrItsCodeAlone() throws {
        #expect(try files(.solve).collection.course == "EC4207")
        try ActionContext(gist: gist, device: device, now: now).edit(Self.course) { $0.course.titleEn = "Graph Theory" }
        let named = try files(.solve).collection
        #expect(named.course == "EC4207 Graph Theory" && named.problemsTeX.contains(#"{\LARGE\bfseries EC4207 Graph Theory}"#))
        #expect(!named.problemsTeX.contains("그래프 이론"))
    }

    @Test func aNoteThatIsNotASummaryNoteHasNoBooklet() throws {
        let free = UUID()
        try run(NoteAdd(id: free, course: Self.course, title: "수업 메모", kind: .free, body: Self.body))
        #expect(throws: ActionError.self) { try run(BookletMake(course: Self.course, note: free, kind: .proof), dryRun: true) }
    }

    @Test func theTheoremsFollowTheNoteWhenSyncedAgain() throws {
        let ctx = try run(BookletTheorems(course: Self.course, note: note))
        #expect(ctx.made == NoteTheorem.setID(note: note))
        let before = try #require(try file().theoremSet(of: note))
        #expect(before.problems.map(\.number) == [Self.hall, "Corollary 1"])
        try run(
            NoteWrite(
                course: Self.course, note: "Notes/기말 02 Hall의 정리.md",
                text: "# Hall의 정리\n\n> [!theorem] Hall의 정리 (교재 3.1.11)\n> 고친 정리\n"))
        try run(BookletTheorems(course: Self.course, note: note))
        let after = try #require(try file().theoremSet(of: note))
        #expect(after.problems.map(\.text) == ["고친 정리"] && after.problems[0].id == before.problems[0].id)
        // 증명 블록을 지워도 전에 읽은 풀이는 남는다.
        #expect(after.problems[0].solution == before.problems[0].solution)
    }

    @Test func aNoteThatCannotBeReadKeepsItsTheorems() throws {
        try run(BookletTheorems(course: Self.course, note: note))
        let before = try #require(try file().theoremSet(of: note))
        // 노트 파일을 읽지 못하면(iCloud에서 아직 내려받지 않았다) 정리가 없는 노트로 읽지 않는다. 묶음을 지우지 않고 알린다.
        try FileManager.default.removeItem(at: try store.fileURL("Notes/기말 02 Hall의 정리.md"))
        #expect(throws: (any Error).self) { try run(BookletTheorems(course: Self.course, note: note)) }
        #expect(throws: (any Error).self) { try run(BookletMake(course: Self.course, note: note, kind: .proof), dryRun: true) }
        #expect(throws: (any Error).self) {
            try run(
                ProblemEnglishWrite(
                    course: Self.course, set: before.id, problem: before.problems[0].id, name: "Theorem 1 Hall's Theorem",
                    text: "Statement."))
        }
        #expect(try file().theoremSet(of: note) == before)
        // 읽기만 하는 목록은 지금의 묶음을 그대로 보인다.
        let ctx = ActionContext(gist: gist, device: device, now: now)
        let shown = BookletDraft.file(try file(), note: note, store: try store, settings: try ctx.settings(), device: device, now: now)
        #expect(shown.theoremSet(of: note) == before)
    }

    @Test func asciimathNotesBecomeTeX() throws {
        let ascii = UUID()
        try ActionContext(gist: gist, device: device, now: now).editSettings { $0.newNoteMath = .asciimath }
        try run(
            NoteAdd(
                id: ascii, course: Self.course, title: "기말 03 König", kind: .unit,
                body: "> [!theorem] König\n> 이분 그래프에서 $alpha'(G) = beta(G)$이고 $sum_(v) d(v) >= 2 abs(M)$이다.\n", units: [unit]))
        try run(BookletTheorems(course: Self.course, note: ascii))
        let text = try #require(try file().theoremSet(of: ascii)?.problems.first?.text)
        #expect(text.contains("\\alpha") && text.contains("\\beta") && text.contains("\\sum") && !text.contains("alpha'(G) = beta"))
    }

    // 노트가 줄을 바꿔 쓴 항목은 문제집에서도 줄마다 찍힌다. 증명은 문단으로 잇는다.
    @Test func aStatementKeepsTheLineEndsOfItsItems() throws {
        let listed = UUID()
        try run(
            NoteAdd(
                id: listed, course: Self.course, title: "기말 04 Inner product", kind: .unit,
                body: "> [!theorem] 6.1\n> The following are true.\n> (a) $x = y$.\n> (b) $y = z$.\n\n"
                    + "> [!proof]\n> First line.\n> Second line.\n", units: [unit]))
        try run(BookletTheorems(course: Self.course, note: listed))
        let theorem = try #require(try file().theoremSet(of: listed)?.problems.first)
        #expect(theorem.text == "The following are true. \\\\{}\n(a) $x = y$. \\\\{}\n(b) $y = z$.")
        #expect(theorem.solution == "First line. Second line.")
    }

    @Test func aProblemMovesBetweenTheProofAndSolveLists() throws {
        let hw = try #require(try file().problemSets.first { $0.id == homework })
        try run(ProblemKindSet(course: Self.course, set: homework, problem: hw.problems[0].id, kind: .proof))
        #expect(try file().problemSets.first { $0.id == homework }?.problems.map(\.kind) == [.proof, nil, nil])
        #expect(try files(.proof).collection.problemCount == 4)
        #expect(throws: ActionError.self) { try files(.solve) }
        // 노트의 정리는 언제나 증명 문제다.
        try run(BookletTheorems(course: Self.course, note: note))
        let theorem = try #require(try file().theoremSet(of: note))
        #expect(throws: ActionError.self) {
            try run(ProblemKindSet(course: Self.course, set: theorem.id, problem: theorem.problems[0].id, kind: .solve))
        }
    }

    @Test func showListsTheCandidatesBeforeAndTheProgressAfter() throws {
        let read = {
            try BookletShow(course: Self.course, note: note, kind: .proof).read(
                ReadContext(ActionContext(gist: gist, device: device, now: now)))
        }
        let before = try read()
        #expect(before.note == "기말 02 Hall의 정리" && before.englishTitle == nil && before.booklet == nil)
        // 목록의 노트 제목과 정리 이름은 노트에 쓴 그대로다.
        #expect(before.problems.map(\.number) == [Self.hall, "Corollary 1", "2"] && before.problems.allSatisfy(\.isDefault))
        #expect(before.sources.map(\.source) == ["assignment", "past_exam", "lecture"] && before.sources.map(\.count) == [1, 0, 2])
        // 영어로 옮길 정리를 표시한다. 과제의 문제는 뽑을 때 영어로 썼다.
        #expect(before.problems.map(\.needsEnglish) == [true, true, false])
        // 보기는 아무것도 쓰지 않는다.
        #expect(try file().theoremSet(of: note) == nil)

        try translate([Self.hall])
        #expect(try read().problems.map(\.needsEnglish) == [false, true, false])
        #expect(try read().englishTitle == "Final 02 Hall's Theorem" && read().note == "기말 02 Hall의 정리")
        #expect(try read().problems.map(\.number) == [Self.hall, "Corollary 1", "2"])
        try make(.proof, "proofs", problems: [before.problems[0].id, before.problems[2].id])
        let booklet = try #require(try file().booklet(note: note, kind: .proof))
        try run(
            ProblemSolve(
                course: Self.course, set: homework, problem: before.problems[2].id, verdict: .partial, basis: .solution, mode: .handwriting,
                run: booklet.id))
        let after = try read()
        #expect(after.problems.map(\.inBooklet) == [true, false, true])
        #expect(after.booklet?.id == booklet.id && after.booklet?.problems == 2 && after.booklet?.graded == 1)
        #expect(after.booklet?.file == "Study/EC4207-기말 02 Hall의 정리-Proofs.pdf")
    }
}
