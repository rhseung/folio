import FolioAI
import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Synchronization
import Testing

@testable import Folio

@MainActor
struct ClaudeModelTests {
    @Test func aContextItemAddedAgainMovesToTheEndAndComesBackFromRemoved() throws {
        let model = ClaudeModel(workspace: try fixtureWorkspace())
        let a = ContextBuilder.material(path: "Lectures/a.pdf", text: "a"), b = ContextBuilder.material(path: "Lectures/b.pdf", text: "b")
        model.add(a)
        model.add(b)
        model.remove(a)
        model.add(a)
        #expect(model.added.map(\.id) == [b.id, a.id])
        #expect(model.removed.isEmpty)
        model.add(nil)
        #expect(model.added.count == 2)
    }

    @Test func switchingChatsClearsTheLastMessageAndRetry() throws {
        let model = ClaudeModel(workspace: try fixtureWorkspace())
        model.status = "복사했습니다"
        model.failed = "질문"
        model.select(nil)
        #expect(model.status == nil && model.failed == nil && model.chatID == nil)
        #expect(model.chatOptions.map(\.label) == ["새 대화"])
    }

    @Test func loadingACourseReadsItsChatsAndNotes() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        #expect(model.chats.isEmpty && model.chatID == nil)
        #expect(model.notes.map(\.title) == ["09-08(화) 매칭"])
        #expect(model.addOptions(course).first?.section == "노트")
    }

    @Test func reopeningThePanelKeepsTheChatAndEachChatsDraft() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        var chat = Chat(device: workspace.device, at: .now, title: "매칭")
        chat.messages = [ChatMessage(role: .user, text: "질문", at: .now), ChatMessage(role: .assistant, text: "답", at: .now)]
        try course.store.save(StoredDocument(new: chat))

        model.load(course)
        #expect(model.chats.count == 1 && model.chatID == nil)
        #expect(model.recentChats.map(\.label) == ["매칭"])

        model.draft = "새 대화에 쓰던 글"
        model.select(chat.id)
        #expect(model.draft.isEmpty)
        model.draft = "이어서 쓰던 글"
        model.load(course)
        #expect(model.chatID == chat.id && model.draft == "이어서 쓰던 글")
        model.select(nil)
        #expect(model.draft == "새 대화에 쓰던 글")
    }

    @Test func theOpenNoteIsReadWhenSentAndAStoppedQuestionCanBeSentAgain() async throws {
        let workspace = try fixtureWorkspace()
        let provider = StoppableProvider()
        let model = ClaudeModel(workspace: workspace, client: { _ in ClaudeClient(provider: provider) })
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let note = try #require(model.notes.first)
        let id = try #require(note.meta.id)
        model.loadOpenNote(id, course: course)
        try (String(contentsOf: note.url, encoding: .utf8) + "\n새로 쓴 줄\n").write(to: note.url, atomically: true, encoding: .utf8)

        model.send("질문", course: course)
        try await until { model.tool != nil }
        let sent = try #require(provider.requests.withLock { $0.first })
        let text = sent.messages.last?.content.compactMap { if case .text(let t, _) = $0 { t } else { nil } }.joined() ?? ""
        #expect(text.contains("새로 쓴 줄"))
        #expect(text.contains("경로: Notes/\(note.url.lastPathComponent)\nID: \(id.uuidString)"))
        #expect(model.partial == nil && model.progress == "읽는 중: note show")

        model.stop()
        try await until { !model.sending }
        #expect(model.failed == "질문" && model.status == "멈췄습니다" && !model.statusIsError)
        #expect(model.draft == "질문")
        #expect(model.chats.isEmpty && model.chatID == nil)
        #expect(try course.store.chats().isEmpty)

        model.send(try #require(model.failed), course: course)
        try await until { !model.sending }
        #expect(model.failed == nil && model.status == nil && model.draft.isEmpty)
        #expect(model.chat?.messages.map(\.text) == ["질문", "답"])
        #expect(try course.store.chats().first?.model.messages.count == 2)
    }

    @Test func toolCallsSayWhetherTheyReadOrPropose() {
        #expect(ClaudeModel.toolLabel("mcp__folio__note_show") == "읽는 중: note show")
        #expect(ClaudeModel.toolLabel("mcp__folio__note_add") == "제안 만드는 중: note add")
        #expect(ClaudeModel.toolLabel("mcp__folio__exam_scope_taught") == "제안 만드는 중: exam scope --taught")
        #expect(ClaudeModel.toolLabel("mcp__folio__action_search") == "액션 찾는 중")
        #expect(ClaudeModel.toolLabel("mcp__folio__action_run") == "실행할 액션 고르는 중")
        #expect(ClaudeModel.toolLabel("mcp__folio__action_run", input: #"{"action": "semest"#) == "실행할 액션 고르는 중")
        #expect(ClaudeModel.toolLabel("mcp__folio__action_run", input: #"{"action": "semester add", "inp"#) == "제안 만드는 중: semester add")
        #expect(
            ClaudeModel.toolLabel("mcp__folio__action_run", input: #"{"action":"exam_scope_taught"}"#) == "제안 만드는 중: exam scope --taught")
        #expect(ClaudeModel.toolLabel("mcp__folio__action_run", input: #"{"action":"folio settings show"}"#) == "읽는 중: settings show")
    }

    func until(_ condition: () -> Bool) async throws {
        let clock = ContinuousClock(), start = clock.now
        while !condition() {
            guard clock.now - start < .seconds(10) else { Issue.record("timed out"); return }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test func errorsReadAsSentences() {
        #expect(ClaudeFailure.message(for: ClaudeError.http(status: 401, body: "")) == "인증에 실패했습니다. API 키나 Claude Code 로그인을 확인하세요.")
        #expect(ClaudeFailure.message(for: ClaudeError.http(status: 500, body: "")) == "요청이 실패했습니다 (HTTP 500).")
        #expect(ClaudeFailure.message(for: ClaudeError.http(status: 0, body: "cli says no")) == "요청이 실패했습니다: cli says no")
        #expect(ClaudeFailure.message(for: ClaudeError.cli(exit: 1, message: "MCP failed")) == "Claude Code가 답하지 못했습니다: MCP failed")
        #expect(ClaudeFailure.message(for: ClaudeError.cli(exit: 3, message: "")) == "Claude Code 실행이 실패했습니다 (종료 코드 3).")
        #expect(
            ClaudeFailure.message(for: ClaudeError.signedOut) == "Claude Code 로그인이 만료되었습니다. 터미널에서 claude auth login을 실행해 다시 로그인하세요.")
    }

    @Test func messagesOfferTheirActionsAsIcons() {
        var chat = Chat(device: UUID(), at: .now)
        let question = ChatMessage(role: .user, text: "질문", at: .now, context: ["과목 요약"])
        let answer = ChatMessage(role: .assistant, text: "답", at: .now, reads: ["note show"])
        chat.messages = [question, answer]
        let html = ClaudeModel.html(chat)
        #expect(html.contains(#"<a class="icon" href="folio://action/copy/\#(answer.id)" title="복사" aria-label="복사">"#))
        #expect(html.contains("folio://action/retry/\(answer.id)") && html.contains("folio://action/edit/\(question.id)"))
        #expect(html.contains("folio://action/copy/\(question.id)"))
        for gone in ["insert", "newnote", "card"] { #expect(!html.contains("folio://action/\(gone)/")) }

        // 답을 기다리는 동안과 제안을 적용한 뒤에는 고치거나 다시 받을 수 없다.
        let busy = ClaudeModel.html(chat, busy: true)
        #expect(!busy.contains("folio://action/retry/") && !busy.contains("folio://action/edit/"))
        var applied = chat
        applied.messages[1].proposals = [ActionProposal(command: "note add", input: .object([:]), applied: true)]
        #expect(ClaudeModel.lastExchange(applied) == nil)
        #expect(!ClaudeModel.html(applied).contains("folio://action/retry/"))

        // 보낸 맥락과 읽은 것은 아이콘을 눌러 펼쳤을 때만 보인다.
        #expect(html.contains("folio://action/context/\(answer.id)") && !html.contains("note show"))
        let shown = ClaudeModel.html(chat, shownContext: [answer.id])
        #expect(shown.contains("과목 요약") && shown.contains("note show"))

        #expect(ClaudeModel.html(chat, partial: "쓰는 중").contains("쓰는 중"))
        #expect(!ClaudeModel.html(chat).contains("SQL("))
    }

    @Test func aProposalAppliesOnceAndARemovalAsksFirst() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let exam = UUID()
        let add = ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(id: exam, course: graphTheory, title: "제안 퀴즈")))
        let remove = ActionProposal(command: ExamRemove.command, input: try JSONValue(ExamRemove(course: graphTheory, exam: exam)))
        #expect(model.describe(add).refusal == nil)
        var chat = Chat(device: workspace.device, at: .now)
        let answer = ChatMessage(role: .assistant, text: "제안했습니다", at: .now, proposals: [add, remove])
        chat.messages = [answer]
        model.replace(StoredDocument(new: chat))
        model.select(chat.id)
        let page = ClaudeModel.html(chat, describe: model.describe)
        #expect(page.contains(#"<div class="proposal"><div class="what">"#))
        #expect(page.contains(#"<a class="yes" href="folio://action/apply/\#(answer.id)/0">"#))
        #expect(!page.contains("SQL("))

        model.apply(message: answer.id, index: 0, course: course, confirmed: false)
        model.apply(message: answer.id, index: 0, course: course, confirmed: false)
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["제안 퀴즈"])
        #expect(model.chat?.messages[0].proposals?[0].applied == true)
        #expect(try course.store.chats().first?.model.messages[0].proposals?[0].applied == true)

        model.apply(message: answer.id, index: 1, course: course, confirmed: false)
        #expect(model.confirming?.index == 1)
        #expect(workspace.course(graphTheory)?.file.exams.count == 1)
        model.apply(message: answer.id, index: 1, course: course, confirmed: true)
        #expect(workspace.course(graphTheory)?.file.exams.isEmpty == true)
    }

    @Test func aProposedFigureShowsBeforeItIsWritten() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let svg =
            #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 20"><rect class="ink" width="10" height="10"/><text x="14" y="14">$x$</text></svg>"#
        let finished = try NoteFigureFinish.finish(svg).svg
        let add = ActionProposal(
            command: NoteFigureAdd.command, input: try JSONValue(NoteFigureAdd(course: graphTheory, name: "graph", svg: svg)))
        let line = model.describe(add)
        #expect(line.refusal == nil)
        #expect(line.change == .figure(finished))
        let html = ClaudeModel.figureHTML(finished)
        let images = html.matches(of: /data:image\/svg\+xml;base64,([A-Za-z0-9+\/=]+)/).compactMap { Data(base64Encoded: String($0.1)) }
        #expect(images.compactMap { String(bytes: $0, encoding: .utf8) } == [finished])
        #expect(html.contains("<details class=\"change\" open>"))
        #expect(!FileManager.default.fileExists(atPath: course.store.fileURL(NoteFigure.path("graph.svg")).path))
        let bad = ActionProposal(
            command: NoteFigureAdd.command,
            input: try JSONValue(NoteFigureAdd(course: graphTheory, name: "g", svg: ##"<svg><rect fill="#222"/></svg>"##)))
        #expect(model.describe(bad).refusal != nil)
    }

    @Test func aFailedProposalKeepsItsReason() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let gone = ActionProposal(command: ExamRemove.command, input: try JSONValue(ExamRemove(course: graphTheory, exam: UUID())))
        var chat = Chat(device: workspace.device, at: .now)
        let answer = ChatMessage(role: .assistant, text: "제안했습니다", at: .now, proposals: [gone])
        chat.messages = [answer]
        model.replace(StoredDocument(new: chat))
        model.select(chat.id)

        model.apply(message: answer.id, index: 0, course: course, confirmed: true)
        let failure = try #require(model.chat?.messages[0].proposals?[0].failure)
        #expect(model.chat?.messages[0].proposals?[0].applied != true)
        #expect(try course.store.chats().first?.model.messages[0].proposals?[0].failure == failure)
        let page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        #expect(page.contains(#"<span class="why">"#))
    }

    @Test func anAppliedNoteProposalShowsInTheNoteLists() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let revision = workspace.notesRevision
        let add = ActionProposal(command: NoteAdd.command, input: try JSONValue(NoteAdd(course: graphTheory, title: "제안 노트")))
        var chat = Chat(device: workspace.device, at: .now)
        let answer = ChatMessage(role: .assistant, text: "제안했습니다", at: .now, proposals: [add])
        chat.messages = [answer]
        model.replace(StoredDocument(new: chat))
        model.select(chat.id)
        model.apply(message: answer.id, index: 0, course: course, confirmed: false)
        #expect(workspace.notesRevision > revision)
    }

    func open(_ proposals: [ActionProposal], in model: ClaudeModel) -> ChatMessage {
        var chat = Chat(device: model.workspace.device, at: .now)
        let answer = ChatMessage(role: .assistant, text: "제안했습니다", at: .now, proposals: proposals)
        chat.messages = [ChatMessage(role: .user, text: "질문", at: .now), answer]
        model.replace(StoredDocument(new: chat))
        model.select(chat.id)
        return answer
    }

    @Test func noteProposalsShowWhatTheyChange() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let note = try #require(model.notes.first)
        let path = course.store.notePath(of: note.url)
        let old = try course.store.read(note)
        let write = ActionProposal(
            command: NoteWrite.command, input: try JSONValue(NoteWrite(course: graphTheory, note: path, text: old + "<b>새 줄</b>\n")))
        let edit = ActionProposal(
            command: NoteEdit.command,
            input: try JSONValue(
                NoteEdit(
                    course: graphTheory, note: path, replacements: [.init(old: "옛 글", new: "새 글\n둘째 줄")], append: "덧붙임")))

        guard case .rewrite(let lines)? = model.describe(write).change else { Issue.record("no diff"); return }
        #expect(lines.last == .added("<b>새 줄</b>"))
        #expect(!lines.contains { if case .removed = $0 { true } else { false } })
        #expect(model.describe(edit).change == .edit([.init(old: "옛 글", new: "새 글\n둘째 줄")], append: "덧붙임"))

        let reword = ActionProposal(
            command: NoteEdit.command,
            input: try JSONValue(NoteEdit(course: graphTheory, note: path, replacements: [.init(old: "첫째 글", new: "첫째 줄")], append: nil)))

        _ = open([write, edit, reword], in: model)
        let page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        func line(_ kind: String, _ sign: String, _ text: String) -> String {
            #"<div class="l \#(kind)"><span class="sign">\#(sign)</span><span class="t">\#(text)</span></div>"#
        }
        // 줄 수는 0이 아닌 쪽만 보인다.
        #expect(
            page.contains(
                #"<span>바뀌는 내용</span><span class="stat"><span class="plus" title="더한 줄 1개" aria-label="더한 줄 1개">+1</span></span>"#))
        #expect(page.contains(line("add", "+", "&lt;b&gt;새 줄&lt;/b&gt;")))
        #expect(!page.contains("<b>새 줄</b>"))
        #expect(page.contains(#"aria-label="더한 줄 3개">+3</span><span class="minus" title="지운 줄 1개" aria-label="지운 줄 1개">−1</span>"#))
        #expect(page.contains(line("del", "−", "옛 글") + line("add", "+", "새 글") + line("add", "+", "둘째 줄")))
        // 한 줄을 고친 것이면 달라진 글자만 강조한다.
        #expect(
            page.contains(line("del", "−", #"첫째 <span class="x">글</span>"#) + line("add", "+", #"첫째 <span class="x">줄</span>"#)))
        #expect(page.contains("끝에 덧붙임"))
        var applied = write
        applied.applied = true
        #expect(model.describe(applied).change == nil)
    }

    @Test func applyingAllAsksOnceAndWritesNothingWhenOneIsRefused() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let (a, b, twin) = (UUID(), UUID(), UUID())
        workspace.run(ExamAdd(id: a, course: graphTheory, title: "퀴즈 1"))
        workspace.run(ExamAdd(id: b, course: graphTheory, title: "퀴즈 2"))
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        func proposal(_ action: some Action) throws -> ActionProposal {
            ActionProposal(command: type(of: action).command, input: try JSONValue(action))
        }

        let refused = open(
            [
                try proposal(ExamAdd(id: twin, course: graphTheory, title: "새 시험")),
                try proposal(ExamAdd(id: twin, course: graphTheory, title: "또")),
            ], in: model)
        #expect(ClaudeModel.html(try #require(model.chat), describe: model.describe).contains("folio://action/applyall/\(refused.id)"))
        model.applyAll(message: refused.id, course: course, confirmed: false)
        #expect(model.confirming == nil)
        #expect(workspace.error?.hasPrefix("2번째 제안이 막혀") == true)
        #expect(workspace.course(graphTheory)?.file.exams.count == 2)
        #expect(model.chat?.messages[1].proposals?.allSatisfy { $0.applied != true } == true)

        let removes = open(
            [
                try proposal(ExamRemove(course: graphTheory, exam: a)), try proposal(ExamRemove(course: graphTheory, exam: b)),
                try proposal(ExamAdd(course: graphTheory, title: "기말")),
            ], in: model)
        model.applyAll(message: removes.id, course: course, confirmed: false)
        let question = try #require(model.confirming)
        #expect(question.index == nil && question.question.split(separator: "\n").count == 2)
        #expect(question.question.contains("퀴즈 1") && question.question.contains("퀴즈 2"))
        #expect(workspace.course(graphTheory)?.file.exams.count == 2)
        model.confirm(question, course: course)
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["기말"])
        #expect(model.chat?.messages[1].proposals?.allSatisfy { $0.applied == true } == true)
        #expect(
            try course.store.chats().first { $0.model.id == model.chatID }?.model.messages[1].proposals?.allSatisfy { $0.applied == true }
                == true)
        #expect(model.status == "제안 3개를 적용했습니다")
    }

    @Test func applyingAllRunsInTheAnswersOrder() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let exam = UUID()
        workspace.run(ExamAdd(id: exam, course: graphTheory, title: "퀴즈"))
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let first = ActionProposal(
            command: ExamSet.command, input: try JSONValue(ExamSet(course: graphTheory, exam: exam, title: .set("첫째"))))
        let second = ActionProposal(
            command: ExamSet.command, input: try JSONValue(ExamSet(course: graphTheory, exam: exam, title: .set("둘째"))))
        let answer = open([first, second], in: model)
        model.applyAll(message: answer.id, course: course, confirmed: false)
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["둘째"])
    }

    @Test func aSupersededProposalIsNotOffered() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let path = course.store.notePath(of: try #require(model.notes.first).url)
        func write(_ text: String) throws -> ActionProposal {
            ActionProposal(command: NoteWrite.command, input: try JSONValue(NoteWrite(course: graphTheory, note: path, text: text)))
        }
        let older = ChatMessage(
            role: .assistant, text: "1", at: .now,
            proposals: [
                try write("첫 안"), ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(course: graphTheory, title: "퀴즈"))),
            ])
        let newer = ChatMessage(role: .assistant, text: "2", at: .now, proposals: [try write("둘째 안")])
        let chat = Chat(device: workspace.device, at: .now, messages: [older, newer])
        let superseded = model.superseded(chat)
        #expect(superseded == [ProposalRef(message: older.id, index: 0)])
        #expect(ClaudeModel.offered(older, superseded: superseded, describe: model.describe) == [1])
        let page = ClaudeModel.html(chat, superseded: superseded, describe: model.describe)
        #expect(page.contains("대체됨"))
        #expect(!page.contains("folio://action/apply/\(older.id)/0"))
        #expect(page.contains("folio://action/apply/\(newer.id)/0"))
        #expect(!page.contains("folio://action/applyall/"))
    }

    @Test func aProposalRejectedAndThenSupersededCanStillBeRestored() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let path = course.store.notePath(of: try #require(model.notes.first).url)
        func write(_ text: String) throws -> ActionProposal {
            ActionProposal(command: NoteWrite.command, input: try JSONValue(NoteWrite(course: graphTheory, note: path, text: text)))
        }
        let older = ChatMessage(role: .assistant, text: "1", at: .now, proposals: [try write("첫 안")])
        model.replace(StoredDocument(new: Chat(device: workspace.device, at: .now, messages: [older])))
        model.select(model.chats.first?.model.id)
        model.dismiss(message: older.id, only: 0, to: true, course: course)

        var doc = try #require(model.chats.first)
        doc.model.messages.append(ChatMessage(role: .assistant, text: "2", at: .now, proposals: [try write("둘째 안")]))
        model.replace(doc)
        #expect(model.superseded(try #require(model.chat)) == [ProposalRef(message: older.id, index: 0)])
        #expect(try #require(model.chat).messages[0].proposals?[0].dismissed == true)

        model.dismiss(message: older.id, only: 0, to: false, course: course)
        #expect(try #require(model.chat).messages[0].proposals?[0].dismissed != true)
        let page = ClaudeModel.html(
            try #require(model.chat), superseded: model.superseded(try #require(model.chat)), describe: model.describe)
        #expect(page.contains("대체됨") && !page.contains("folio://action/restore/"))
    }

    @Test func aProposalOnAnEarlierOneWaitsForIt() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let exam = UUID()
        let add = ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(id: exam, course: graphTheory, title: "퀴즈")))
        let rename = ActionProposal(
            command: ExamSet.command, input: try JSONValue(ExamSet(course: graphTheory, exam: exam, title: .set("쪽지 시험"))), after: [0])
        let answer = open([add, rename], in: model)
        var page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        #expect(page.contains("앞의 1번 제안"))
        #expect(page.contains("folio://action/apply/\(answer.id)/0"))
        #expect(!page.contains("folio://action/apply/\(answer.id)/1"))
        #expect(ClaudeModel.offered(answer, superseded: [], describe: model.describe) == [0, 1])

        model.apply(message: answer.id, index: 1, course: course, confirmed: false)
        #expect(workspace.error?.contains("1번") == true)
        #expect(workspace.course(graphTheory)?.file.exams.isEmpty == true)

        model.apply(message: answer.id, index: 0, course: course, confirmed: false)
        page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        #expect(page.contains("folio://action/apply/\(answer.id)/1"))
        model.apply(message: answer.id, index: 1, course: course, confirmed: false)
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["쪽지 시험"])
    }

    @Test func aProposalOnARefusedOneIsBlocked() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let exam = UUID()
        workspace.run(ExamAdd(id: exam, course: graphTheory, title: "퀴즈"))
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let add = ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(id: exam, course: graphTheory, title: "또 퀴즈")))
        let rename = ActionProposal(
            command: ExamSet.command, input: try JSONValue(ExamSet(course: graphTheory, exam: UUID(), title: .set("x"))), after: [0])
        let answer = open([add, rename], in: model)
        let page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        #expect(page.contains("적용할 수 없어 함께 막혔습니다"))
        #expect(ClaudeModel.offered(answer, superseded: [], describe: model.describe).isEmpty)
    }

    @Test func applyingAllRunsAnEditOfANoteMadeBeforeIt() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        let note = UUID()
        let add = ActionProposal(
            command: NoteAdd.command, input: try JSONValue(NoteAdd(id: note, course: graphTheory, title: "증명 모음", body: "첫 줄\n")))
        let edit = ActionProposal(
            command: NoteEdit.command,
            input: try JSONValue(NoteEdit(course: graphTheory, note: "Notes/증명 모음.md", replacements: [], append: "덧붙인 줄")), after: [0])
        let answer = open([add, edit], in: model)
        #expect(workspace.refusal([try #require(workspace.action(add)), try #require(workspace.action(edit))]) != nil)
        #expect(ClaudeModel.offered(answer, superseded: [], describe: model.describe) == [0, 1])
        model.applyAll(message: answer.id, course: course, confirmed: false)
        #expect(model.chat?.messages[1].proposals?.allSatisfy { $0.applied == true } == true, "\(workspace.error ?? "")")
        let store = try #require(workspace.course(graphTheory)).store
        let text = try store.read(try #require(try store.note(id: note)))
        #expect(text.contains("첫 줄") && text.contains("덧붙인 줄"), "\(text)")
    }

    // 답을 쓰는 동안 페이지를 1초에 두 번 그리므로, 제안의 dry run은 폴더가 바뀔 때만 다시 계산해야 한다.
    @Test func proposalLinesAreWorkedOutOncePerFolderChange() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        _ = open([ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(course: graphTheory, title: "퀴즈")))], in: model)
        let chat = try #require(model.chat)
        _ = model.page(chat)
        _ = model.page(chat)
        #expect(model.described == 1)
        workspace.run(UnitAdd(course: graphTheory, title: "매칭"))
        _ = model.page(chat)
        #expect(model.described == 2)
    }

    @Test func theLastAnswerCanBeAskedAgainAndTheLastQuestionEdited() async throws {
        let workspace = try fixtureWorkspace()
        let provider = NumberedProvider()
        let model = ClaudeModel(workspace: workspace, client: { _ in ClaudeClient(provider: provider) })
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        model.send("질문", course: course)
        try await until { !model.sending }
        #expect(model.chat?.messages.map(\.text) == ["질문", "답 1"])
        #expect(model.chat?.messages.last?.reads == ["note show"])

        model.retry(course: course)
        try await until { !model.sending }
        #expect(model.chat?.messages.map(\.text) == ["질문", "답 2"])

        let question = try #require(model.chat?.messages.first)
        model.edit(question.id)
        #expect(model.draft == "질문" && model.editing == question.id)
        model.cancelEditing()
        #expect(model.draft.isEmpty && model.editing == nil)

        model.edit(question.id)
        model.send("고친 질문", course: course)
        try await until { !model.sending }
        #expect(model.chat?.messages.map(\.text) == ["고친 질문", "답 3"] && model.editing == nil)
        #expect(try course.store.chats().first?.model.messages.map(\.text) == ["고친 질문", "답 3"])

        // 다시 받다가 실패하면 원래 질문과 답이 남는다.
        provider.fails.withLock { $0 = true }
        model.retry(course: course)
        try await until { !model.sending }
        #expect(model.chat?.messages.map(\.text) == ["고친 질문", "답 3"])
        #expect(model.statusIsError && model.failed == nil)
    }

    @Test func aSelectionAndDroppedFilesJoinTheContext() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        func hasSelection() -> Bool { model.built(course).included.contains { $0.id == ContextBuilder.selectionID } }

        let picked = ContextBuilder.selection("첫 줄\n둘째 줄", in: "09-08(화) 매칭")
        #expect(picked.title == "선택: 09-08(화) 매칭 2줄")
        model.pick(picked)
        #expect(hasSelection())
        model.remove(picked)
        #expect(!hasSelection())
        // 뺀 뒤에 다른 글을 고르면 다시 싣는다.
        model.pick(ContextBuilder.selection("다른 글", in: "09-08(화) 매칭"))
        #expect(hasSelection())
        model.pick(nil)
        #expect(!hasSelection())

        let note = try #require(model.notes.first)
        #expect(model.attach(note.url, course: course))
        #expect(model.added.last?.title.contains(note.title) == true)
        let outside = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
        try "밖에서 온 글".write(to: outside, atomically: true, encoding: .utf8)
        #expect(model.attach(outside, course: course))
        #expect(model.added.last?.text == "밖에서 온 글")
        #expect(!model.attach(outside.appendingPathExtension("missing"), course: course))
    }

    @Test func aChatOutsideACourseLivesInTheGistFolder() async throws {
        let workspace = try fixtureWorkspace()
        let provider = NumberedProvider()
        let model = ClaudeModel(workspace: workspace, client: { _ in ClaudeClient(provider: provider) })
        model.load(nil)
        let semester = try #require(model.built(nil).included.first)
        #expect(semester.title == "이번 학기 과목")
        for course in workspace.currentCourses { #expect(semester.text.contains(course.file.course.title)) }
        #expect(model.addOptions(nil).isEmpty)

        model.send("이번 주에 뭐부터 하지?", course: nil)
        try await until { !model.sending }
        #expect(model.chat?.messages.map(\.text) == ["이번 주에 뭐부터 하지?", "답 1"])
        #expect(try #require(workspace.gist).chatFolder.chats().count == 1)
        for course in workspace.courses { #expect(try course.store.chats().isEmpty) }

        model.removeChat(course: nil)
        #expect(try #require(workspace.gist).chatFolder.chats().isEmpty)
    }

    @Test func aProposalIsRejectedAndRestored() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        model.load(course)
        func add(_ title: String) throws -> ActionProposal {
            ActionProposal(id: UUID(), command: NoteAdd.command, input: try JSONValue(NoteAdd(course: graphTheory, title: title)))
        }
        let answer = open([try add("첫 노트"), try add("둘째 노트")], in: model)
        func proposals() -> [ActionProposal] { model.chat?.messages[1].proposals ?? [] }
        func page() throws -> String { ClaudeModel.html(try #require(model.chat), describe: model.describe) }

        // 기다리는 제안은 할 일의 꼴로 보이고, 거절과 적용을 함께 내놓는다.
        #expect(try page().contains("만들기") && !(try page().contains("만들었습니다")))
        #expect(try page().contains("folio://action/dismiss/\(answer.id)/0") && page().contains("folio://action/dismissall/\(answer.id)"))

        model.dismiss(message: answer.id, only: 0, to: true, course: course)
        #expect(proposals().map { $0.dismissed == true } == [true, false])
        #expect(ClaudeModel.offered(try #require(model.chat?.messages[1]), superseded: [], describe: model.describe) == [1])
        #expect(try page().contains("folio://action/restore/\(answer.id)/0") && !page().contains("folio://action/apply/\(answer.id)/0"))
        #expect(try course.store.chats().first?.model.messages[1].proposals?.first?.dismissed == true)
        #expect(try #require(model.chat).pending(course: graphTheory, targets: Actions.targets).count == 1)

        model.dismiss(message: answer.id, only: 0, to: false, course: course)
        #expect(proposals().allSatisfy { $0.dismissed != true })

        model.dismiss(message: answer.id, only: nil, to: true, course: course)
        #expect(proposals().allSatisfy { $0.dismissed == true })
        #expect(try #require(model.chat).pending(course: graphTheory, targets: Actions.targets).isEmpty)
    }

    @Test func aChatIsRenamedAndRemoved() throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        var chat = Chat(device: workspace.device, at: .now, title: "매칭")
        chat.messages = [ChatMessage(role: .user, text: "질문", at: .now), ChatMessage(role: .assistant, text: "답", at: .now)]
        try course.store.save(StoredDocument(new: chat))
        model.load(course)
        model.select(chat.id)

        model.startRenaming()
        #expect(model.renaming == "매칭")
        model.renaming = "  Hall의 정리  "
        model.rename(course: course)
        #expect(model.renaming == nil && model.chat?.title == "Hall의 정리")
        #expect(try course.store.chats().map(\.model.title) == ["Hall의 정리"])

        model.draft = "쓰던 글"
        model.removeChat(course: course)
        #expect(model.chatID == nil && model.chats.isEmpty && model.draft.isEmpty)
        #expect(try course.store.chats().isEmpty)
    }
}

final class NumberedProvider: ClaudeProvider {
    let count = Mutex(0)
    let fails = Mutex(false)

    func send(_ request: MessagesRequest) async throws -> MessagesResponse {
        try await send(request) { _ in }
    }

    func send(_ request: MessagesRequest, onEvent: @escaping @Sendable (StreamEvent) -> Void) async throws -> MessagesResponse {
        await Task.yield()
        if fails.withLock({ $0 }) { throw ClaudeError.http(status: 500, body: "") }
        let n = count.withLock {
            $0 += 1; return $0
        }
        onEvent(.turn)
        onEvent(.tool("mcp__folio__note_show"))
        onEvent(.text("답 \(n)"))
        return FakeProvider.reply("답 \(n)")
    }
}

final class StoppableProvider: ClaudeProvider {
    let requests = Mutex<[MessagesRequest]>([])

    func send(_ request: MessagesRequest) async throws -> MessagesResponse {
        try await send(request) { _ in }
    }

    func send(_ request: MessagesRequest, onEvent: @escaping @Sendable (StreamEvent) -> Void) async throws -> MessagesResponse {
        let first = requests.withLock {
            $0.append(request); return $0.count == 1
        }
        if first {
            let events: [StreamEvent] = [.turn, .text("Look at the note."), .tool("mcp__folio__note_show"), .turn]
            events.forEach(onEvent)
            try await Task.sleep(for: .seconds(60))
        }
        onEvent(.turn)
        onEvent(.text("답"))
        return FakeProvider.reply("답")
    }
}
