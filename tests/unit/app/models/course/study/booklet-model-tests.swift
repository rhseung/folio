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

    // Hall의 정리 노트(정리 하나와 그 증명, 증명 없는 따름정리 하나)와 그 단원의 과제(증명 하나, 풀이 둘), 교재 문제 하나다.
    func made() throws -> Made {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "Hall의 정리"))?.made)
        workspace.run(
            SettingsSet(
                settings: {
                    var s = workspace.settings; s.newNoteMath = .latex; return s
                }()))
        let body = """
            # Hall의 정리

            > [!theorem] Hall
            > 모든 $S \\subseteq X$에 대해 $|N(S)| \\ge |S|$이면 $X$를 포화하는 매칭이 있다.

            > [!proof]
            > $|X|$에 대한 귀납법으로 보인다.

            > [!corollary]
            > 정규 이분 그래프에는 완전 매칭이 있다.
            """
        let note = try #require(
            workspace.run(NoteAdd(course: graphTheory, title: "기말 02 Hall의 정리", kind: .unit, body: body, units: [unit]))?.made)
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
        #expect(proof.exists && proof.title == "증명 문제집" && proof.subtitle == "그래프 이론, 기말 02 Hall의 정리")
        #expect(proof.sheet == nil && proof.booklet == nil)
        // 노트의 정리가 맨 앞이고 묶음의 문제는 묶음과 번호로 부른다. 교재는 꺼져 있다.
        #expect(proof.rows.map(\.title) == ["Theorem 1 Hall", "Corollary 1", "HW06, 2번"])
        #expect(proof.rows.allSatisfy(\.picked) && proof.rows.map { $0.menu != nil } == [false, false, true])
        #expect(proof.rows[0].detail.hasPrefix("렉처, 모든 $S") && proof.rows[2].detail == "과제, Prove that $G$ has a perfect matching.")
        // 노트의 정리는 만들 때 영어로 옮긴다. 과제의 문제는 뽑을 때 영어로 썼다.
        #expect(proof.rows.map(\.translates) == [true, true, false])
        #expect(proof.sources.map(\.title) == ["과제", "족보", "렉처"] && proof.sources.map(\.isOn) == [true, true, true])
        #expect(proof.sources.map(\.count) == ["문제 1", "문제 0", "문제 2"] && proof.sources[2].detail == "기말 02 Hall의 정리")
        #expect(proof.problemsNote(proof.rows) == "3, 고름 3" && proof.footer == "문제 3, 풀이 1" && proof.canMake)
        // 목록을 보는 것만으로는 노트의 정리를 묶음으로 쓰지 않는다.
        #expect(m.workspace.course(graphTheory)?.file.theoremSet(of: m.note) == nil)

        let solve = model(m, .solve)
        #expect(solve.title == "문제풀이 문제집" && solve.rows.map(\.title) == ["HW06, 1번", "HW06, 3번"])
        #expect(solve.sources.map(\.title) == ["과제", "족보", "렉처", "교재 연습"] && solve.sources.last?.isOn == false)
        // 교재를 켜면 그 문제가 더해지고, 문제를 누르면 빠진다.
        solve.toggle(.textbook)
        #expect(solve.rows.map(\.title) == ["HW06, 1번", "HW06, 3번", "교재 7.4, 9번"] && solve.footer == "문제 3, 풀이 1")
        solve.toggle(solve.rows[1])
        #expect(solve.rows.map(\.picked) == [true, false, true] && solve.problemsNote(solve.rows) == "3, 고름 2")
        solve.toggle(.assignment)
        solve.toggle(.textbook)
        #expect(solve.rows.isEmpty && !solve.canMake)
        #expect(BookletModel(workspace: m.workspace, courseId: graphTheory, noteId: UUID(), kind: .proof).exists == false)
    }

    static let solved = #"{"figure":null,"solutionFigure":null,"solution":"Apply Hall's theorem."}"#
    // 정리의 영어 이름은 노트에 쓴 이름과 다르다. 앱의 목록은 노트의 이름을, 문제집은 영어 이름을 쓴다.
    static let hall =
        #"{"name":"Theorem 1 Hall's Theorem","text":"If $|N(S)| \\ge |S|$ for every $S \\subseteq X$, some matching saturates $X$."}"#
    static let titled = #"{"title":"Final 02 Hall's Theorem"}"#
    // 풀이 쓰기와 옮기기의 답으로 함께 읽히는 답이다. 한 번에 넷씩 맡기므로 어느 답이 어느 요청에 갈지 정해지지 않아, 여럿을
    // 함께 맡기는 테스트는 같은 답을 돌려준다.
    static func either(solution: String?) -> MessagesResponse {
        let written = solution.map { "\"\($0)\"" } ?? "null"
        return FakeProvider.reply(
            #"{"figure":null,"solutionFigure":null,"title":"Final 02","name":"Statement 1","text":"Statement.","solution":\#(written)}"#)
    }

    // 만든 문제집의 `.tex`다. 빌드 폴더에 남아 있다.
    func tex(_ m: Made, _ booklet: Booklet, solutions: Bool = false) throws -> String {
        let course = try #require(m.workspace.course(graphTheory))
        let files = ProblemCollectionFiles(
            store: course.store, file: course.file, semester: nil, author: "", problems: booklet.problems,
            edition: ProblemCollectionFiles.Edition(note: m.note, kind: booklet.kind))
        return try String(contentsOf: solutions ? files.solutionsTeX : files.problemsTeX, encoding: .utf8)
    }

    func ask(_ request: MessagesRequest?) -> String {
        request?.messages[0].content.compactMap { if case .text(let t, _) = $0 { t } else { nil } }.joined() ?? ""
    }

    @Test func makingBuildsThePDFsAndOpensTheBookletsPage() async throws {
        let m = try made()
        let proof = model(m, .proof)
        proof.toggle(proof.rows[1])
        // Claude가 과제 문제의 빠진 풀이를 쓰고, 노트의 제목과 넣은 정리의 진술을 차례로 영어로 옮긴다. 증명은 보내지 않는다.
        let fake = FakeProvider(responses: [
            FakeProvider.reply(Self.solved), FakeProvider.reply(Self.titled), FakeProvider.reply(Self.hall),
        ])
        proof.claudeStandIn = ClaudeClient(provider: fake)
        await proof.make()
        #expect(proof.failure == nil && !proof.building && !proof.asksToReplace && proof.translating == nil)
        let requests = await fake.requests
        #expect(requests.count == 3 && ask(requests[1]) == "<course>그래프 이론</course>\n<title>기말 02 Hall의 정리</title>")
        #expect(ask(requests[2]).contains("<theorem name=\"Theorem 1 Hall\">") && !ask(requests[2]).contains("귀납법"))
        let file = try #require(m.workspace.course(graphTheory)?.file)
        let booklet = try #require(file.booklet(note: m.note, kind: .proof))
        let theorems = try #require(file.theoremSet(of: m.note))
        #expect(booklet.problems == [theorems.problems[0].id, m.homework.problems[1].id] && proof.booklet == booklet)
        #expect(file.materials.first { $0.id == booklet.materialId }?.path == "Study/EC4207-기말 02 Hall의 정리-Proofs.pdf")
        // 정리의 진술은 영어로 찍힌다. 문제의 글은 노트의 글 그대로 남는다.
        #expect(theorems.problems[0].text.contains("포화하는 매칭이 있다") && theorems.problems[0].currentEnglish != nil)
        let printed = try tex(m, booklet)
        #expect(printed.contains("some matching saturates $X$.") && !printed.contains("포화하는") && !printed.contains("귀납법"))
        // 풀이집의 풀이는 노트의 증명 그대로다. 사용자가 읽고 이해하는 글이라 옮기지 않는다.
        let answers = try tex(m, booklet, solutions: true)
        #expect(answers.contains("$|X|$에 대한 귀납법으로 보인다.") && answers.contains("Apply Hall's theorem."))
        // 노트의 제목과 정리의 이름도 영어로 찍힌다. 과목은 영어 이름이 없어 코드만 찍힌다. 옮긴 제목은 노트에 적어 둔다.
        #expect(file.notes.first { $0.id == m.note }?.currentEnglishTitle == "Final 02 Hall's Theorem")
        #expect(theorems.problems[0].number == "Theorem 1 Hall" && theorems.problems[0].currentEnglish?.name == "Theorem 1 Hall's Theorem")
        // 칸 머리는 정리의 이름뿐이다. 노트의 제목은 절 제목에 한 번 찍힌다.
        #expect(printed.contains(#"\prob[0.150]{Theorem 1 Hall's Theorem}{}"#) && answers.contains(#"\sol{Theorem 1 Hall's Theorem}{}"#))
        for tex in [printed, answers] {
            #expect(tex.contains("Final 02 Hall's Theorem \u{2013} Proofs") && !tex.contains("Problem Theorem"))
            #expect(!tex.contains("Hall의 정리") && !tex.contains("그래프 이론") && tex.contains(#"{\LARGE\bfseries EC4207}"#))
        }

        // 문제집이 생기면 같은 화면이 그 문제집의 페이지를 보인다. 문제는 문제집에 찍힌 차례다. 화면의 노트 제목과 정리 이름은
        // 노트에 쓴 그대로다.
        let sheet = try #require(proof.sheet)
        #expect(sheet.title == "증명 문제집" && sheet.subtitle == "기말 02 Hall의 정리, 문제 2")
        #expect(sheet.rows.map(\.title) == ["Theorem 1 Hall", "HW06, 2번"])
        #expect(sheet.collection?.url.lastPathComponent == "EC4207-기말 02 Hall의 정리-Proofs.pdf" && !sheet.isGraded)
        #expect(proof.sheet === sheet)
        // 채점 전에는 풀이집을 접은 행으로 두고, 채점한 뒤에는 문제집 옆의 단추로 연다.
        #expect(sheet.foldsSolutions && sheet.solutionsName == "EC4207-기말 02 Hall의 정리-Proofs-Solutions.pdf")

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
        #expect(!reopened.foldsSolutions)
    }

    // 영어로 옮기지 못한 정리가 든 증명 문제집은 만들지 않는다. 노트의 한국어 진술이 문제로 찍히기 때문이다(#577). 그 정리를 빼면
    // Claude 없이도 만든다.
    @Test func aProofBookletWaitsForClaudeOrGoesWithoutTheTheorems() async throws {
        let m = try made()
        let proof = model(m, .proof)
        await proof.make()
        #expect(proof.failure == "정리 2개를 영어로 옮기려면 Claude가 연결되어 있어야 해요. 그 정리를 빼고 만들 수도 있어요.")
        #expect(proof.notice == proof.failure && proof.booklet == nil && proof.sheet == nil && proof.canMake)
        #expect(m.workspace.course(graphTheory)?.file.materials.contains { $0.path.hasSuffix("Proofs.pdf") } == false)
        // 이유가 가리키는 정리는 목록의 꼬리표로 보인다.
        #expect(proof.rows.map(\.translates) == [true, true, false])

        // Claude가 답하지 못해도 만들지 않는다.
        proof.claudeStandIn = ClaudeClient(provider: FakeProvider(responses: []))
        await proof.make()
        #expect(proof.failure == "정리 2개는 영어로 옮기지 못했어요. 다시 만들면 다시 옮겨요. 그 정리를 빼고 만들 수도 있어요.")
        #expect(proof.booklet == nil && proof.translating == nil)
        // 풀이 쓰기 둘, 노트 제목 하나, 정리 둘을 맡긴다. 답이 넷뿐이면 정리 하나가 옮겨지지 않아, 남은 정리 하나를 알린다. 정리 둘은
        // 함께 맡기므로 어느 쪽이 남을지는 정해지지 않는다.
        let half = FakeProvider(responses: Array(repeating: Self.either(solution: nil), count: 4))
        proof.claudeStandIn = ClaudeClient(provider: half)
        await proof.make()
        #expect(proof.failure?.hasPrefix("정리 1개는 영어로 옮기지 못했어요.") == true && proof.booklet == nil)
        #expect(await half.requests.count == 5)
        // 문제집을 만들지 못해도 옮긴 제목은 남아 다음에 다시 묻지 않는다.
        #expect(m.workspace.course(graphTheory)?.file.notes.first { $0.id == m.note }?.currentEnglishTitle == "Final 02")
        #expect(proof.rows.map(\.translates).filter { $0 }.count == 1 && !proof.rows[2].translates)
        // 옮긴 정리의 행은 문제집에 찍힐 영어 글을 보이고, 옮기지 못한 정리의 행은 노트의 글을 보인다.
        #expect(proof.rows.prefix(2).filter { !$0.translates }.map(\.detail) == ["렉처, Statement."])
        let left = try #require(proof.rows.first { $0.translates })
        #expect(left.detail != "렉처, Statement." && left.detail.hasPrefix("렉처, "))

        // 옮기지 못한 정리를 빼면 Claude 없이 만든다.
        proof.claudeStandIn = nil
        proof.toggle(left)
        #expect(proof.rows.map(\.translates) == [false, false, false])
        await proof.make()
        let booklet = try #require(proof.booklet)
        #expect(proof.failure == nil && booklet.problems.count == 2)
        let printed = try tex(m, booklet)
        #expect(printed.contains("Statement.") && !printed.contains("완전 매칭이 있다") && !printed.contains("포화하는"))
        #expect(printed.contains("]{Statement 1}{}") && !printed.contains("Hall의 정리"))
    }

    // 정리를 모두 옮겼어도 그 노트의 영어 제목이 없으면 만들지 않는다. 노트의 제목이 절 제목과 칸 머리에 찍히기 때문이다.
    @Test func aProofBookletWaitsForTheNotesEnglishTitle() async throws {
        let m = try made()
        m.workspace.run(BookletTheorems(course: graphTheory, note: m.note))
        let set = NoteTheorem.setID(note: m.note)
        for block in ["Theorem 1 Hall", "Corollary 1"] {
            m.workspace.run(
                ProblemEnglishWrite(
                    course: graphTheory, set: set, problem: NoteTheorem.problemID(note: m.note, name: block), name: block,
                    text: "Statement."))
        }
        let proof = model(m, .proof)
        #expect(proof.rows.map(\.translates) == [false, false, false])
        // 풀이가 있는 정리만 넣는다. 풀이가 없는 문제를 넣으면 Claude에게 풀이 쓰기도 맡긴다.
        proof.toggle(proof.rows[1])
        proof.toggle(proof.rows[2])
        await proof.make()
        #expect(proof.failure == "정리가 든 노트의 제목을 영어로 옮기려면 Claude가 연결되어 있어야 해요. 그 정리를 빼고 만들 수도 있어요.")
        #expect(proof.booklet == nil)
        // 한글이 남은 제목은 받지 않는다. 받으면 문제집에 한국어 글자가 찍힌다.
        let korean = FakeProvider(responses: [FakeProvider.reply(#"{"title":"Final 02 Hall의 정리"}"#)])
        proof.claudeStandIn = ClaudeClient(provider: korean)
        await proof.make()
        #expect(proof.failure == "정리가 든 노트의 제목을 영어로 옮기지 못했어요. 다시 만들면 다시 옮겨요. 그 정리를 빼고 만들 수도 있어요.")
        #expect(proof.booklet == nil && proof.translating == nil)
        #expect(await korean.requests.count == 1)

        let good = FakeProvider(responses: [FakeProvider.reply(Self.titled)])
        proof.claudeStandIn = ClaudeClient(provider: good)
        await proof.make()
        let booklet = try #require(proof.booklet)
        #expect(proof.failure == nil && booklet.problems.count == 1)
        #expect(await good.requests.count == 1)
        let titled = try tex(m, booklet)
        #expect(titled.contains(#"\prob[0.150]{Theorem 1 Hall}{}"#) && titled.contains(#"\problemset{Final 02 Hall's Theorem}"#))
    }

    // 정리가 없는 문제집은 Claude 없이도 만든다. 영어 제목이 없으면 표지에 노트의 제목을 빼고 찍고, Claude가 있으면 그때 옮긴다.
    @Test func aSolveBookletLeavesTheTitleOutUntilClaudeTranslatesIt() async throws {
        let m = try made()
        let solve = model(m, .solve)
        await solve.make()
        let first = try #require(solve.booklet)
        #expect(solve.failure == nil && m.workspace.course(graphTheory)?.file.notes.first { $0.id == m.note }?.englishTitle == nil)
        for tex in [try tex(m, first), try tex(m, first, solutions: true)] {
            #expect(tex.contains(#"{\small Problems \quad "#) && !tex.contains("Hall의 정리") && !tex.contains("그래프 이론"))
        }
        // 화면의 제목은 그대로다.
        #expect(solve.sheet?.subtitle == "기말 02 Hall의 정리, 문제 2")

        // Claude가 답하지 못해도 제목 없이 만든다. 풀이가 없는 문제의 풀이 쓰기와 제목 옮기기를 맡긴다.
        solve.edit()
        let silent = FakeProvider(responses: [])
        solve.claudeStandIn = ClaudeClient(provider: silent)
        await solve.make()
        #expect(solve.failure == nil && !solve.editing && solve.translating == nil)
        #expect(try tex(m, try #require(solve.booklet)).contains(#"{\small Problems \quad "#))

        solve.edit()
        let fake = FakeProvider(responses: [FakeProvider.reply(Self.solved), FakeProvider.reply(Self.titled)])
        solve.claudeStandIn = ClaudeClient(provider: fake)
        await solve.make()
        #expect(solve.failure == nil && !solve.editing)
        let titling = await fake.requests.last
        #expect(ask(titling) == "<course>그래프 이론</course>\n<title>기말 02 Hall의 정리</title>")
        #expect(try tex(m, try #require(solve.booklet)).contains("Final 02 Hall's Theorem \u{2013} Problems"))
        // 옮긴 제목은 증명 문제집도 읽는다. 다시 묻지 않는다.
        #expect(m.workspace.course(graphTheory)?.file.notes.first { $0.id == m.note }?.currentEnglishTitle == "Final 02 Hall's Theorem")
        solve.claudeStandIn = nil
        solve.edit()
        await solve.make()
        #expect(try tex(m, try #require(solve.booklet)).contains("Final 02 Hall's Theorem \u{2013} Problems"))
    }

    @Test func aTranslatedTheoremIsAskedAgainOnlyAfterItsBlockChanges() async throws {
        let m = try made()
        let proof = model(m, .proof)
        // 과제 문제와 따름정리의 빠진 풀이 둘을 쓰고, 그다음 노트 제목과 정리 둘을 옮긴다.
        let fake = FakeProvider(responses: Array(repeating: Self.either(solution: "By induction on $|X|$."), count: 5))
        proof.claudeStandIn = ClaudeClient(provider: fake)
        await proof.make()
        let first = try #require(proof.booklet)
        #expect(proof.failure == nil && first.problems.count == 3)
        #expect(await fake.requests.count == 5)
        #expect(try tex(m, first, solutions: true).contains("By induction on $|X|$."))

        // 다시 만들 때는 옮긴 글을 그대로 쓴다. Claude가 없어도 된다.
        proof.claudeStandIn = nil
        proof.edit()
        #expect(proof.rows.map(\.translates) == [false, false, false])
        await proof.make()
        #expect(proof.failure == nil && !proof.editing)

        // 노트에서 증명만 고치면 다시 옮기지 않는다. 풀이는 옮기지 않고 노트의 증명 그대로 찍는다.
        let course = try #require(m.workspace.course(graphTheory))
        let note = try #require(try course.store.note(id: m.note))
        let proved = try course.store.read(note).replacingOccurrences(of: "귀납법", with: "강한 귀납법")
        m.workspace.run(NoteWrite(course: graphTheory, note: course.store.notePath(of: note.url), text: proved))
        proof.edit()
        #expect(proof.rows.map(\.translates) == [false, false, false])
        await proof.make()
        #expect(proof.failure == nil)
        #expect(try tex(m, try #require(proof.booklet), solutions: true).contains("$|X|$에 대한 강한 귀납법으로 보인다."))

        // 진술을 고치면 그 정리만 다시 옮긴다.
        let stated = proved.replacingOccurrences(of: "모든 $S", with: "임의의 $S")
        m.workspace.run(NoteWrite(course: graphTheory, note: course.store.notePath(of: note.url), text: stated))
        proof.edit()
        #expect(proof.rows.map(\.translates) == [true, false, false] && proof.rows[0].detail.hasPrefix("렉처, 임의의 $S"))
        await proof.make()
        #expect(proof.failure?.hasPrefix("정리 1개를 영어로 옮기려면") == true)
        let again = FakeProvider(responses: [FakeProvider.reply(#"{"name":"Theorem 1 Hall","text":"Statement for any $S$."}"#)])
        proof.claudeStandIn = ClaudeClient(provider: again)
        await proof.make()
        #expect(proof.failure == nil)
        // 노트의 제목은 이미 옮겼으므로 다시 묻지 않는다.
        let asked = await again.requests
        #expect(asked.count == 1 && ask(asked.first).contains("Theorem 1 Hall") && ask(asked.first).contains("임의의 $S"))
        #expect(try tex(m, try #require(proof.booklet)).contains("Statement for any $S$."))

        // 노트의 이름을 바꾸면 제목만 다시 옮긴다.
        let renamed = try #require(m.workspace.course(graphTheory))
        let file = try #require(try renamed.store.note(id: m.note))
        m.workspace.run(NoteMove(course: graphTheory, note: renamed.store.notePath(of: file.url), to: "기말 02 Hall과 König"))
        proof.claudeStandIn = nil
        proof.edit()
        await proof.make()
        #expect(proof.failure?.hasPrefix("정리가 든 노트의 제목을 영어로 옮기려면") == true)
        let retitled = FakeProvider(responses: [FakeProvider.reply(#"{"title":"Final 02 Hall and König"}"#)])
        proof.claudeStandIn = ClaudeClient(provider: retitled)
        await proof.make()
        let retitling = await retitled.requests
        #expect(proof.failure == nil && ask(retitling.first).contains("<title>기말 02 Hall과 König</title>"))
        #expect(retitling.count == 1)
        #expect(try tex(m, try #require(proof.booklet)).contains("Final 02 Hall and König \u{2013} Proofs"))
    }

    // 과목의 연습 문제집에 노트의 정리를 넣어도 같은 규칙이다.
    @Test func aPracticeCollectionTranslatesTheTheoremsItHolds() async throws {
        let m = try made()
        m.workspace.run(BookletTheorems(course: graphTheory, note: m.note))
        let theorem = NoteTheorem.problemID(note: m.note, name: "Theorem 1 Hall")
        let sheet = SolveSheetModel(
            workspace: m.workspace, course: graphTheory, mode: .handwriting, problems: [theorem], planItem: nil, minutes: 0)
        await sheet.buildCollection()
        #expect(sheet.collectionFailure == "정리 1개를 영어로 옮기려면 Claude가 연결되어 있어야 해요." && sheet.collection == nil)
        sheet.claudeStandIn = ClaudeClient(
            provider: FakeProvider(responses: [FakeProvider.reply(Self.titled), FakeProvider.reply(Self.hall)]))
        await sheet.buildCollection()
        #expect(sheet.collectionFailure == nil && sheet.collection != nil && sheet.translating == nil)
        // 화면의 행은 노트에 쓴 이름이다.
        #expect(sheet.rows.map(\.title) == ["Theorem 1 Hall"])

        // 채점에는 찍힌 영어 진술을 준다. 노트의 한국어 진술을 주지 않는다. 이름표는 칸 머리에 찍힌 정리의 영어 이름이고, 절
        // 제목에 찍힌 노트의 영어 제목을 함께 준다.
        let grader = FakeProvider(responses: [
            FakeProvider.reply(#"{"grades":[{"item":1,"verdict":"correct","reason":null,"feedback":[],"page":2}]}"#)
        ])
        sheet.claudeStandIn = ClaudeClient(provider: grader)
        let pdf = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".pdf")
        try Data("%PDF-1.4".utf8).write(to: pdf)
        sheet.submit(pdf)
        await sheet.grade()
        let asked = ask(await grader.requests.last)
        #expect(sheet.gradeFailure == nil && sheet.rows.first?.graded?.verdict == .correct)
        #expect(asked.contains("some matching saturates") && !asked.contains("포화하는"))
        #expect(
            asked.contains(#"label="Theorem 1 Hall's Theorem" section="Final 02 Hall's Theorem">"#) && !asked.contains("Hall의 정리"))
        let course = try #require(m.workspace.course(graphTheory))
        let files = ProblemCollectionFiles(store: course.store, file: course.file, semester: nil, author: "", problems: [theorem])
        let printed = try String(contentsOf: files.problemsTeX, encoding: .utf8)
        #expect(printed.contains(#"\prob[0.150]{Theorem 1 Hall's Theorem}{}"#))
    }

    // 노트를 고친 뒤 묶음을 맞추지 않은 채 연습 문제집을 만들어도, 고친 블록을 옮겨 한 번에 만든다.
    @Test func aPracticeCollectionTranslatesTheNotesBlocksAsTheyAreNow() async throws {
        let m = try made()
        m.workspace.run(BookletTheorems(course: graphTheory, note: m.note))
        let course = try #require(m.workspace.course(graphTheory))
        let note = try #require(try course.store.note(id: m.note))
        let body = try course.store.read(note).replacingOccurrences(of: "모든 $S", with: "임의의 $S")
        m.workspace.run(NoteWrite(course: graphTheory, note: course.store.notePath(of: note.url), text: body))

        let theorem = NoteTheorem.problemID(note: m.note, name: "Theorem 1 Hall")
        let sheet = SolveSheetModel(
            workspace: m.workspace, course: graphTheory, mode: .handwriting, problems: [theorem], planItem: nil, minutes: 0)
        let fake = FakeProvider(responses: [FakeProvider.reply(Self.titled), FakeProvider.reply(Self.hall)])
        sheet.claudeStandIn = ClaudeClient(provider: fake)
        await sheet.buildCollection()
        #expect(sheet.collectionFailure == nil && sheet.collection != nil)
        let asked = await fake.requests
        #expect(asked.count == 2 && ask(asked.last).contains("임의의 $S"))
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
        try Data("%PDF by hand".utf8).write(to: course.store.fileURL("Study/EC4207-기말 02 Hall의 정리-Problems.pdf"))
        let solve = model(m, .solve)
        await solve.make()
        #expect(solve.asksToReplace && solve.notice != nil && solve.booklet == nil)
        solve.replace()
        #expect(!solve.asksToReplace && solve.booklet != nil && solve.sheet != nil)
    }
}
