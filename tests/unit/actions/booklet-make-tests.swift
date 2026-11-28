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
        # 홀의 정리

        > [!theorem] Hall
        > 이분 그래프에 $X$를 모두 덮는 매칭이 있을 필요충분조건은 모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$인 것이다.

        > [!proof]
        > $|X|$에 대한 **귀납법**으로 보인다.

        > [!corollary]
        > 모든 $k$-정규 이분 그래프에는 완전 매칭이 있다.
        """

    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
        try run(UnitAdd(id: unit, course: Self.course, title: "홀의 정리 단원"))
        try run(UnitAdd(id: other, course: Self.course, title: "채색 단원"))
        // 새 노트의 수식 문법은 설정을 따른다. 이 노트의 수식은 TeX다.
        try ActionContext(gist: gist, device: device, now: now).editSettings { $0.newNoteMath = .latex }
        try run(NoteAdd(id: note, course: Self.course, title: "기말 02 홀의 정리", kind: .unit, body: Self.body, units: [unit]))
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

    @Test func aProofBookletHoldsTheNotesTheoremsAndTheProofProblemsOfItsUnits() throws {
        let f = try files(.proof)
        #expect(f.problemsPath == "Study/EC4207-기말 02 홀의 정리-Proofs.pdf")
        #expect(f.solutionsPath == "Study/EC4207-기말 02 홀의 정리-Proofs-Solutions.pdf")
        #expect(f.answersFileName == "EC4207-기말 02 홀의 정리-Proofs-Answers.pdf")
        // 빌드 폴더 안의 이름에는 공백과 한글이 없다.
        #expect(f.problemsTeX.lastPathComponent.allSatisfy { $0.isASCII && $0 != " " })
        // 정리가 맨 앞이고, 블록의 마크다운은 LaTeX 본문이 된다. 증명 블록이 풀이다.
        let tex = f.collection.problemsTeX
        let theorem = try #require(tex.range(of: "{기말 02 홀의 정리}{Theorem 1 Hall}"))
        let assigned = try #require(tex.range(of: "{HW06}{2}"))
        #expect(theorem.lowerBound < assigned.lowerBound && !tex.contains("{HW06}{1}") && !tex.contains("{HW06}{3}"))
        #expect(tex.contains("모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$인 것이다.") && tex.contains("기말 02 홀의 정리 \u{2013} Proofs"))
        #expect(f.collection.solutionsTeX.contains("$|X|$에 대한 \\textbf{귀납법}으로 보인다."))
        #expect(f.collection.problemCount == 3)

        let ctx = try make(.proof, "proofs")
        let after = try file()
        let booklet = try #require(after.booklet(note: note, kind: .proof))
        #expect(ctx.made == booklet.id && booklet.id == Booklet.id(note: note, kind: .proof))
        let set = try #require(after.theoremSet(of: note))
        #expect(set.problems.map(\.number) == ["Theorem 1 Hall", "Corollary 1"] && set.problems[0].solution?.contains("귀납법") == true)
        let hw = try #require(after.problemSets.first { $0.id == homework })
        #expect(booklet.problems == set.problems.map(\.id) + [hw.problems[1].id])
        #expect(booklet.sources == BookletSource.defaults)
        let problems = try #require(after.materials.first { $0.id == booklet.materialId })
        let solutions = try #require(after.materials.first { $0.id == booklet.solutionMaterialId })
        #expect(problems.path == f.problemsPath && problems.builtHash == problems.hash && solutions.solutionOf == problems.id)
        #expect(try store.readText(f.problemsPath) == "%PDF proofs" && after.violations.isEmpty)
    }

    @Test func aSolveBookletIsAnotherBookletOfTheSameNote() throws {
        // 문제풀이 문제집은 노트의 정리를 묶음으로 쓰지 않고, 이미 쓴 묶음을 건드리지도 않는다.
        try make(.solve, "problems")
        #expect(try file().theoremSet(of: note) == nil)
        try make(.proof, "proofs")
        try make(.solve, "problems")
        let after = try file()
        #expect(after.theoremSet(of: note)?.problems.count == 2)
        let solve = try #require(after.booklet(note: note, kind: .solve))
        let hw = try #require(after.problemSets.first { $0.id == homework })
        #expect(after.booklets.count == 2 && solve.problems == [hw.problems[0].id])
        #expect(try store.readText("Study/EC4207-기말 02 홀의 정리-Problems.pdf") == "%PDF problems")
        #expect(try store.readText("Study/EC4207-기말 02 홀의 정리-Proofs.pdf") == "%PDF proofs")
    }

    @Test func makingAgainChangesTheSameBookletAndItsPDF() throws {
        try make(.proof, "first")
        let first = try #require(try file().booklet(note: note, kind: .proof))
        let theorem = try #require(try file().theoremSet(of: note)?.problems.first)
        try make(.proof, "second", problems: [theorem.id])
        let after = try file()
        let second = try #require(after.booklet(note: note, kind: .proof))
        #expect(after.booklets.count == 1 && second.id == first.id && second.problems == [theorem.id])
        #expect(second.materialId == first.materialId && second.createdAt == first.createdAt)
        #expect(try store.readText("Study/EC4207-기말 02 홀의 정리-Proofs.pdf") == "%PDF second")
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
        let ctx = try run(BookletMake(course: Self.course, note: note, kind: .proof), dryRun: true)
        #expect(ctx.changes.map(\.kind) == [.added, .added])
        let after = try file()
        #expect(after.booklets.isEmpty && after.theoremSet(of: note) == nil)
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
        #expect(before.problems.map(\.number) == ["Theorem 1 Hall", "Corollary 1"])
        try run(NoteWrite(course: Self.course, note: "Notes/기말 02 홀의 정리.md", text: "# 홀의 정리\n\n> [!theorem] Hall\n> 고친 정리\n"))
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
        try FileManager.default.removeItem(at: try store.fileURL("Notes/기말 02 홀의 정리.md"))
        #expect(throws: (any Error).self) { try run(BookletTheorems(course: Self.course, note: note)) }
        #expect(throws: (any Error).self) { try run(BookletMake(course: Self.course, note: note, kind: .proof), dryRun: true) }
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
                id: ascii, course: Self.course, title: "기말 03 쾨니그", kind: .unit,
                body: "> [!theorem] König\n> 이분 그래프에서 $alpha'(G) = beta(G)$이고 $sum_(v) d(v) >= 2 abs(M)$이다.\n", units: [unit]))
        try run(BookletTheorems(course: Self.course, note: ascii))
        let text = try #require(try file().theoremSet(of: ascii)?.problems.first?.text)
        #expect(text.contains("\\alpha") && text.contains("\\beta") && text.contains("\\sum") && !text.contains("alpha'(G) = beta"))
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
        #expect(before.note == "기말 02 홀의 정리" && before.booklet == nil)
        #expect(before.problems.map(\.number) == ["Theorem 1 Hall", "Corollary 1", "2"] && before.problems.allSatisfy(\.isDefault))
        #expect(before.sources.map(\.source) == ["assignment", "past_exam", "lecture"] && before.sources.map(\.count) == [1, 0, 2])
        // 보기는 아무것도 쓰지 않는다.
        #expect(try file().theoremSet(of: note) == nil)

        try make(.proof, "proofs", problems: [before.problems[0].id, before.problems[2].id])
        let booklet = try #require(try file().booklet(note: note, kind: .proof))
        try run(
            ProblemSolve(
                course: Self.course, set: homework, problem: before.problems[2].id, verdict: .partial, basis: .solution, mode: .handwriting,
                run: booklet.id))
        let after = try read()
        #expect(after.problems.map(\.inBooklet) == [true, false, true])
        #expect(after.booklet?.id == booklet.id && after.booklet?.problems == 2 && after.booklet?.graded == 1)
        #expect(after.booklet?.file == "Study/EC4207-기말 02 홀의 정리-Proofs.pdf")
    }
}
