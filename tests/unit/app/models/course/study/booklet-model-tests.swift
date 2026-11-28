import FolioAI
import FolioActions
import FolioDomain
import FolioStorage
import Foundation
import Testing

@testable import Folio

// 정리 노트의 문제집 화면은 문제집이 없으면 재료와 문제를 골라 만들고, 있으면 그 문제집의 페이지를 보인다(#577).
@MainActor
struct BookletModelTests {
    struct Made {
        let workspace: Workspace
        let note: UUID
        let unit: UUID
        let homework: ProblemSet
    }

    // 홀의 정리 노트(정리 하나와 그 증명, 증명 없는 따름정리 하나)와 그 단원의 과제(증명 하나, 풀이 둘), 교재 문제 하나다.
    func made() throws -> Made {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "홀의 정리"))?.made)
        workspace.run(
            SettingsSet(
                settings: {
                    var s = workspace.settings; s.newNoteMath = .latex; return s
                }()))
        let body = """
            # 홀의 정리

            > [!theorem] Hall
            > 모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$이면 $X$를 포화하는 매칭이 있다.

            > [!proof]
            > $|X|$에 대한 귀납법으로 보인다.

            > [!corollary]
            > 정규 이분 그래프에는 완전 매칭이 있다.
            """
        let note = try #require(
            workspace.run(NoteAdd(course: graphTheory, title: "기말 02 홀의 정리", kind: .unit, body: body, units: [unit]))?.made)
        let problems = [
            Problem(number: "1", text: "Find a maximum matching.", unitIds: [unit], solution: "Take $x_1y_1$."),
            Problem(number: "2", text: "Prove that $G$ has a perfect matching.", unitIds: [unit]),
            Problem(number: "3", text: "Find a set violating Hall's condition.", unitIds: [unit]),
        ]
        workspace.run(ProblemSetAdd(course: graphTheory, title: "HW06", source: .assignment, problems: problems))
        workspace.run(
            ProblemSetAdd(
                course: graphTheory, title: "교재 7.4", source: .textbook,
                problems: [Problem(number: "9", text: "Compute it.", unitIds: [unit])]))
        let homework = try #require(workspace.course(graphTheory)?.file.problemSets.first { $0.title == "HW06" })
        return Made(workspace: workspace, note: note, unit: unit, homework: homework)
    }

    func model(_ m: Made, _ kind: ProblemKind) -> BookletModel {
        BookletModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note, kind: kind)
    }

    @Test func theBuilderListsTheSourcesAndTheNotesProblemsOfTheKind() throws {
        let m = try made()
        let proof = model(m, .proof)
        #expect(proof.exists && proof.title == "증명 문제집" && proof.subtitle == "그래프 이론 · 기말 02 홀의 정리")
        #expect(proof.sheet == nil && proof.booklet == nil)
        // 노트의 정리가 맨 앞이고 묶음의 문제는 묶음과 번호로 부른다. 교재는 꺼져 있다.
        #expect(proof.rows.map(\.title) == ["Theorem 1 Hall", "Corollary 1", "HW06 · 2번"])
        #expect(proof.rows.allSatisfy(\.picked) && proof.rows.map { $0.menu != nil } == [false, false, true])
        #expect(proof.rows[0].detail.hasPrefix("렉처 · 모든 $S") && proof.rows[2].detail == "과제 · Prove that $G$ has a perfect matching.")
        #expect(proof.sources.map(\.title) == ["과제", "족보", "렉처"] && proof.sources.map(\.isOn) == [true, true, true])
        #expect(proof.sources.map(\.count) == ["문제 1", "문제 0", "문제 2"] && proof.sources[2].detail == "기말 02 홀의 정리")
        #expect(proof.problemsNote(proof.rows) == "3 · 고름 3" && proof.footer == "문제 3 · 풀이 1" && proof.canMake)
        // 목록을 보는 것만으로는 노트의 정리를 묶음으로 쓰지 않는다.
        #expect(m.workspace.course(graphTheory)?.file.theoremSet(of: m.note) == nil)

        let solve = model(m, .solve)
        #expect(solve.title == "문제풀이 문제집" && solve.rows.map(\.title) == ["HW06 · 1번", "HW06 · 3번"])
        #expect(solve.sources.map(\.title) == ["과제", "족보", "렉처", "교재 연습"] && solve.sources.last?.isOn == false)
        // 교재를 켜면 그 문제가 더해지고, 문제를 누르면 빠진다.
        solve.toggle(.textbook)
        #expect(solve.rows.map(\.title) == ["HW06 · 1번", "HW06 · 3번", "교재 7.4 · 9번"] && solve.footer == "문제 3 · 풀이 1")
        solve.toggle(solve.rows[1])
        #expect(solve.rows.map(\.picked) == [true, false, true] && solve.problemsNote(solve.rows) == "3 · 고름 2")
        solve.toggle(.assignment)
        solve.toggle(.textbook)
        #expect(solve.rows.isEmpty && !solve.canMake)
        #expect(BookletModel(workspace: m.workspace, courseId: graphTheory, noteId: UUID(), kind: .proof).exists == false)
    }

    @Test func makingBuildsThePDFsAndOpensTheBookletsPage() async throws {
        let m = try made()
        let proof = model(m, .proof)
        proof.toggle(proof.rows[1])
        await proof.make()
        #expect(proof.failure == nil && !proof.building && !proof.asksToReplace)
        let file = try #require(m.workspace.course(graphTheory)?.file)
        let booklet = try #require(file.booklet(note: m.note, kind: .proof))
        let theorems = try #require(file.theoremSet(of: m.note))
        #expect(booklet.problems == [theorems.problems[0].id, m.homework.problems[1].id] && proof.booklet == booklet)
        #expect(file.materials.first { $0.id == booklet.materialId }?.path == "Study/EC4207-기말 02 홀의 정리-Proofs.pdf")

        // 문제집이 생기면 같은 화면이 그 문제집의 페이지를 보인다. 문제는 문제집에 찍힌 차례다.
        let sheet = try #require(proof.sheet)
        #expect(sheet.title == "증명 문제집" && sheet.subtitle == "기말 02 홀의 정리 · 문제 2")
        #expect(sheet.rows.map(\.title) == ["Theorem 1 Hall", "HW06 · 2번"])
        #expect(sheet.collection?.url.lastPathComponent == "EC4207-기말 02 홀의 정리-Proofs.pdf" && !sheet.isGraded)
        #expect(proof.sheet === sheet)

        // 계획의 증명 단계는 이 문제집으로 받은 채점만큼 찬다.
        let study = try #require(m.workspace.study(of: graphTheory))
        #expect(study.progress(of: booklet, since: nil) == PlanProgress(done: 0, total: 2))
        m.workspace.run(
            ProblemSolve(
                course: graphTheory, set: m.homework.id, problem: m.homework.problems[1].id, verdict: .partial, basis: .solution,
                mode: .handwriting, reason: .method, feedback: ["귀납 가정을 쓰지 않았다."], run: booklet.id))
        #expect(m.workspace.study(of: graphTheory)?.progress(of: booklet, since: nil) == PlanProgress(done: 1, total: 2))
        // 화면을 다시 열면 채점이 기록에서 돌아온다.
        let reopened = try #require(model(m, .proof).sheet)
        #expect(reopened.rows.map { $0.graded?.verdict } == [nil, .partial] && reopened.rows[1].graded?.reason == .method)
        #expect(reopened.rows[1].attempt != nil && reopened.isGraded && reopened.ungraded.count == 1)
    }

    @Test func remakingStartsFromTheBookletAndKeepsItsGrades() async throws {
        let m = try made()
        let solve = model(m, .solve)
        await solve.make()
        let first = try #require(solve.booklet)
        #expect(first.problems == [m.homework.problems[0].id, m.homework.problems[2].id])
        m.workspace.run(
            ProblemSolve(
                course: graphTheory, set: m.homework.id, problem: first.problems[0], verdict: .correct, basis: .solution,
                mode: .handwriting, run: first.id))

        // 다시 만들기는 그 문제집의 재료와 문제에서 시작한다. 취소하면 문제집의 페이지로 돌아간다.
        solve.edit()
        #expect(solve.editing && solve.sheet == nil && solve.rows.map(\.picked) == [true, true])
        solve.cancelEdit()
        #expect(solve.sheet != nil)
        solve.edit()
        solve.toggle(solve.rows[1])
        await solve.make()
        let second = try #require(solve.booklet)
        #expect(!solve.editing && second.id == first.id && second.problems == [first.problems[0]])
        #expect(solve.sheet?.rows.map { $0.graded?.verdict } == [.correct])
    }

    @Test func aBookletMadeByHandUnderTheSameNameIsAskedAbout() async throws {
        let m = try made()
        let course = try #require(m.workspace.course(graphTheory))
        try FileManager.default.createDirectory(at: course.store.fileURL("Study"), withIntermediateDirectories: true)
        try Data("%PDF by hand".utf8).write(to: course.store.fileURL("Study/EC4207-기말 02 홀의 정리-Problems.pdf"))
        let solve = model(m, .solve)
        await solve.make()
        #expect(solve.asksToReplace && solve.notice != nil && solve.booklet == nil)
        solve.replace()
        #expect(!solve.asksToReplace && solve.booklet != nil && solve.sheet != nil)
    }
}
