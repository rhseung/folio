import CoreGraphics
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

    @Test func applyAllQuestionCountsTheRestSoTheDialogFitsTheWindow() {
        let lines = (1...30).map { "제안 \($0)" }
        #expect(ClaudeModel.question(Array(lines.prefix(4))) == lines.prefix(4).joined(separator: "\n"))
        #expect(ClaudeModel.question(lines) == ["제안 1", "제안 2", "제안 3", "그 밖의 제안 27개도 함께 적용합니다."].joined(separator: "\n"))
    }

    @Test func switchingChatsClearsTheLastMessageAndRetry() throws {
        let model = ClaudeModel(workspace: try fixtureWorkspace())
        model.status = "복사했습니다"
        model.failed = "질문"
        model.select(nil)
        #expect(model.status == nil && model.failed == nil && model.chatID == nil)
        #expect(model.chatOptions.map(\.label) == ["새 대화"])
    }

    @Test func loadingACourseReadsItsChatsAndNotes() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        #expect(model.chats.isEmpty && model.chatID == nil)
        #expect(model.notes.map(\.title) == ["09-08(화) 매칭"])
        #expect(model.addOptions(course).first?.section == "노트")
    }

    @Test func reopeningThePanelKeepsTheChatAndEachChatsDraft() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        var chat = Chat(device: workspace.device, at: .now, title: "매칭")
        chat.messages = [ChatMessage(role: .user, text: "질문", at: .now), ChatMessage(role: .assistant, text: "답", at: .now)]
        try course.store.save(StoredDocument(new: chat))

        await model.load(course)
        #expect(model.chats.count == 1 && model.chatID == nil)
        #expect(model.recentChats.map(\.label) == ["매칭"])

        model.draft = "새 대화에 쓰던 글"
        model.select(chat.id)
        #expect(model.draft.isEmpty)
        model.draft = "이어서 쓰던 글"
        await model.load(course)
        #expect(model.chatID == chat.id && model.draft == "이어서 쓰던 글")
        model.select(nil)
        #expect(model.draft == "새 대화에 쓰던 글")
    }

    @Test func theOpenNoteIsReadWhenSentAndAStoppedQuestionCanBeSentAgain() async throws {
        let workspace = try fixtureWorkspace()
        let provider = StoppableProvider()
        let model = ClaudeModel(workspace: workspace, client: { _ in ClaudeClient(provider: provider) })
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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

    // 대화의 모델은 설정을 바꾸지 않고 그 대화 파일에만 남는다. 새 대화는 다시 기본값으로 시작한다.
    @Test func aChatKeepsItsOwnModelAndNewChatsStartFromTheDefault() async throws {
        let workspace = try fixtureWorkspace()
        let provider = FakeProvider(responses: [FakeProvider.reply("답"), FakeProvider.reply("답")])
        let model = ClaudeModel(workspace: workspace, client: { _ in ClaudeClient(provider: provider) })
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        workspace.claudeModels = [ModelInfo(id: "model-a", name: "A"), ModelInfo(id: "model-b", name: "B")]
        var settings = workspace.settings
        settings.defaultModel = "model-a"
        workspace.saveSettings(settings)
        let other = try #require(model.modelOptions.map(\.id).first { $0 != model.defaultModel })

        model.chooseModel(other, course: course)
        #expect(model.chatModel == other && model.overridesModel)
        model.send("질문", course: course)
        try await until { !model.sending }
        #expect(await provider.requests.first?.model == other)
        #expect(try course.store.chats().first?.model.model == other)
        #expect(workspace.settings.model(for: .chat).model == nil && model.defaultModel == "model-a")

        model.chooseModel(model.defaultModel, course: course)
        #expect(!model.overridesModel && model.chat?.model == nil)
        model.select(nil)
        #expect(model.chatModel == model.defaultModel)
    }

    // 화면이 맥락과 함께 넘긴 요청(카드의 이의 제기)이다. 글이 있으면 하던 대화가 아니라 새 대화로 바로 보낸다.
    @Test func aRequestFromAScreenIsSentInANewChatOrWaitsInTheDraft() async throws {
        let workspace = try fixtureWorkspace()
        let provider = NumberedProvider()
        let model = ClaudeModel(workspace: workspace, client: { _ in ClaudeClient(provider: provider) })
        let course = try #require(workspace.course(graphTheory))
        let page = ContextBuilder.material(path: "Lectures/a.pdf", text: "a"),
            card = ContextBuilder.material(path: "Lectures/b.pdf", text: "b")

        // 글이 없는 요청은 맥락만 싣고 질문은 사용자가 쓴다.
        model.take(ContextAsk(items: [page]), course: course)
        #expect(model.added == [page] && !model.sending && model.chats.isEmpty)

        model.send("하던 대화", course: course)
        try await until { !model.sending }
        let before = try #require(model.chatID)
        model.take(ContextAsk(items: [card], question: "이 카드가 맞는지 확인해 줘."), course: course)
        #expect(model.sending && model.chatID != before)
        try await until { !model.sending }
        #expect(model.chat?.messages.map(\.text) == ["이 카드가 맞는지 확인해 줘.", "답 2"])
        #expect(try course.store.chats().count == 2 && model.chats.count == 2)
        // 새 대화는 이 요청의 항목만 싣는다. 앞서 더해 둔 항목이나 앞의 요청이 실은 카드가 따라가면 무엇을 묻는지 흐려진다.
        let sent = try #require(model.chat?.messages.first?.context)
        #expect(sent.contains(card.title) && !sent.contains(page.title) && model.added == [card])
        let other = ContextBuilder.material(path: "Lectures/c.pdf", text: "c")
        model.take(ContextAsk(items: [other], question: "이 카드가 맞는지 확인해 줘."), course: course)
        try await until { !model.sending }
        let next = try #require(model.chat?.messages.first?.context)
        #expect(next.contains(other.title) && !next.contains(card.title) && model.added == [other])

        // 키가 없으면 보내지 못하므로 새 대화의 입력 칸에 둔다.
        let keyless = ClaudeModel(workspace: workspace)
        await keyless.load(course)
        keyless.select(before)
        keyless.take(ContextAsk(items: [card], question: "이 카드가 맞는지 확인해 줘."), course: course)
        #expect(!keyless.sending && keyless.chatID == nil && keyless.draft == "이 카드가 맞는지 확인해 줘." && keyless.added == [card])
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

    func until(within limit: Duration = .seconds(10), _ condition: () -> Bool) async throws {
        let clock = ContinuousClock(), start = clock.now
        while !condition() {
            guard clock.now - start < limit else { Issue.record("timed out"); return }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test func errorsReadAsSentences() {
        #expect(ClaudeFailure.message(for: ClaudeError.http(status: 401, body: "")) == "인증에 실패했습니다. API 키를 확인하세요.")
        #expect(ClaudeFailure.message(for: ClaudeError.http(status: 500, body: "")) == "요청이 실패했습니다 (HTTP 500).")
        #expect(ClaudeFailure.message(for: ClaudeError.http(status: 0, body: "no reply")) == "요청이 실패했습니다: no reply")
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

    @Test func askingAgainDismissesTheProposalsLeftWaiting() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace, client: { _ in ClaudeClient(provider: StoppableProvider()) })
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        let add = ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(course: graphTheory, title: "제안 퀴즈")))
        var applied = add
        applied.applied = true
        var chat = Chat(device: workspace.device, at: .now)
        chat.messages = [ChatMessage(role: .assistant, text: "제안했습니다", at: .now, proposals: [add, applied])]
        model.replace(StoredDocument(new: chat))
        model.select(chat.id)

        model.send("다른 질문", course: course)
        let proposals = try #require(model.chat?.messages.first?.proposals)
        #expect(proposals.map(\.dismissed) == [true, nil] && proposals.map(\.applied) == [nil, true])
        #expect(model.waitingCount == 0)
        model.stop()
        try await until { !model.sending }
    }

    // 다른 대화의 제안을 적용하는 동안에도 이 대화의 단추는 눌린다. 잠금은 적용하는 대화에만 건다.
    @Test func applyingInAnotherChatLeavesThisChatsButtonsOn() {
        let proposal = ActionProposal(command: "exam add", input: .object([:]))
        var other = Chat(device: UUID(), at: .now)
        let running = ChatMessage(role: .assistant, text: "다른 답", at: .now, proposals: [proposal])
        other.messages = [running]
        var chat = Chat(device: UUID(), at: .now)
        let answer = ChatMessage(role: .assistant, text: "답", at: .now, proposals: [proposal])
        chat.messages = [answer]
        let elsewhere: Set<ProposalRef> = [ProposalRef(message: running.id, index: 0)]

        #expect(ClaudeModel.html(chat, applying: elsewhere).contains("folio://action/apply/\(answer.id)/0"))
        #expect(!ClaudeModel.html(other, applying: elsewhere).contains("folio://action/dismiss/\(running.id)/0"))
    }

    @Test func earlierWaitingProposalsShowAgainAtTheEndOfTheChat() {
        func proposal(_ title: String) -> ActionProposal { ActionProposal(command: title, input: .object([:])) }
        var done = proposal("applied"), refused = proposal("refused")
        done.applied = true
        refused.dismissed = true
        let first = ChatMessage(role: .assistant, text: "첫 답", at: .now, proposals: [proposal("early"), done, refused])
        let question = ChatMessage(role: .user, text: "다른 질문", at: .now)
        let last = ChatMessage(role: .assistant, text: "마지막 답", at: .now, proposals: [proposal("late")])
        var chat = Chat(device: UUID(), at: .now)
        chat.messages = [first, question, last]

        let html = ClaudeModel.html(chat)
        let carried = html.components(separatedBy: #"data-id="carried">"#)
        #expect(carried.count == 2)
        let block = carried[1].components(separatedBy: #"<div class="msg"#)[0]
        #expect(block.contains("앞에서 기다리는 제안 1개"))
        #expect(block.contains("folio://action/apply/\(first.id)/0"))
        // 적용했거나 거절한 제안, 이미 끝에 있는 마지막 답의 제안은 다시 보이지 않는다.
        #expect(!block.contains("/\(first.id)/1") && !block.contains("/\(first.id)/2") && !block.contains("\(last.id)"))

        // 답을 기다리는 질문이 끝이면 앞의 제안이 모두 내려온다.
        chat.messages.append(ChatMessage(role: .user, text: "또 질문", at: .now))
        #expect(ClaudeModel.html(chat).contains("앞에서 기다리는 제안 2개"))

        chat.messages[0].proposals?[0].dismissed = true
        chat.messages[2].proposals?[0].applied = true
        #expect(!ClaudeModel.html(chat).contains(#"data-id="carried""#))
    }

    @Test func aProposalAppliesOnceAndARemovalAsksFirst() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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
        await model.applyTask?.value
        model.apply(message: answer.id, index: 0, course: course, confirmed: false)
        await model.applyTask?.value
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["제안 퀴즈"])
        #expect(model.chat?.messages[0].proposals?[0].applied == true)
        #expect(try course.store.chats().first?.model.messages[0].proposals?[0].applied == true)

        model.apply(message: answer.id, index: 1, course: course, confirmed: false)
        await model.applyTask?.value
        #expect(model.confirming?.index == 1)
        #expect(workspace.course(graphTheory)?.file.exams.count == 1)
        model.apply(message: answer.id, index: 1, course: course, confirmed: true)
        await model.applyTask?.value
        #expect(workspace.course(graphTheory)?.file.exams.isEmpty == true)
    }

    @Test func aProposedFigureShowsBeforeItIsWritten() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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

    @Test func aFailedProposalKeepsItsReason() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        let gone = ActionProposal(command: ExamRemove.command, input: try JSONValue(ExamRemove(course: graphTheory, exam: UUID())))
        var chat = Chat(device: workspace.device, at: .now)
        let answer = ChatMessage(role: .assistant, text: "제안했습니다", at: .now, proposals: [gone])
        chat.messages = [answer]
        model.replace(StoredDocument(new: chat))
        model.select(chat.id)

        model.apply(message: answer.id, index: 0, course: course, confirmed: true)
        await model.applyTask?.value
        let failure = try #require(model.chat?.messages[0].proposals?[0].failure)
        #expect(model.chat?.messages[0].proposals?[0].applied != true)
        #expect(try course.store.chats().first?.model.messages[0].proposals?[0].failure == failure)
        let page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        #expect(page.contains(#"<span class="why">"#))
    }

    @Test func anAppliedNoteProposalShowsInTheNoteLists() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        let revision = workspace.notesRevision
        let add = ActionProposal(command: NoteAdd.command, input: try JSONValue(NoteAdd(course: graphTheory, title: "제안 노트")))
        var chat = Chat(device: workspace.device, at: .now)
        let answer = ChatMessage(role: .assistant, text: "제안했습니다", at: .now, proposals: [add])
        chat.messages = [answer]
        model.replace(StoredDocument(new: chat))
        model.select(chat.id)
        model.apply(message: answer.id, index: 0, course: course, confirmed: false)
        await model.applyTask?.value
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

    @Test func noteProposalsShowWhatTheyChange() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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

    @Test func applyingAllAsksOnceAndWritesNothingWhenOneIsRefused() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let (a, b, twin) = (UUID(), UUID(), UUID())
        workspace.run(ExamAdd(id: a, course: graphTheory, title: "퀴즈 1"))
        workspace.run(ExamAdd(id: b, course: graphTheory, title: "퀴즈 2"))
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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
        await model.applyTask?.value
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
        await model.applyTask?.value
        let question = try #require(model.confirming)
        #expect(question.index == nil && question.question.split(separator: "\n").count == 2)
        #expect(question.question.contains("퀴즈 1") && question.question.contains("퀴즈 2"))
        #expect(workspace.course(graphTheory)?.file.exams.count == 2)
        model.confirm(question, course: course)
        await model.applyTask?.value
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["기말"])
        #expect(model.chat?.messages[1].proposals?.allSatisfy { $0.applied == true } == true)
        #expect(
            try course.store.chats().first { $0.model.id == model.chatID }?.model.messages[1].proposals?.allSatisfy { $0.applied == true }
                == true)
        #expect(model.status == "제안 3개를 적용했습니다")
    }

    @Test func chatsWithWaitingProposalsAreListedAndCanBeDismissedAtOnce() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        func add(_ title: String) throws -> ActionProposal {
            ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(course: graphTheory, title: title)))
        }
        var waiting = Chat(device: workspace.device, at: .now, title: "퀴즈 넣기")
        waiting.messages = [ChatMessage(role: .assistant, text: "", at: .now, proposals: [try add("퀴즈 1"), try add("퀴즈 2")])]
        var done = Chat(device: workspace.device, at: .now, title: "끝난 대화")
        var applied = try add("퀴즈 3")
        applied.applied = true
        done.messages = [ChatMessage(role: .assistant, text: "", at: .now, proposals: [applied])]
        try course.store.save(StoredDocument(new: waiting))
        try course.store.save(StoredDocument(new: done))

        await model.load(course)
        #expect(model.waitingChats == [ClaudeModel.WaitingChat(id: waiting.id, title: "퀴즈 넣기", count: 2)])
        #expect(model.waitingCount == 2)
        #expect(model.chatOptions.first { $0.id == waiting.id }?.badge == "제안 2개")
        #expect(model.chatOptions.first { $0.id == done.id }?.badge == nil)

        model.dismissWaiting(in: waiting.id, course: course)
        #expect(model.waitingChats.isEmpty)
        let saved = try #require(try course.store.chats().first { $0.model.id == waiting.id })
        #expect(saved.model.messages[0].proposals?.map(\.dismissed) == [true, true])
        #expect(workspace.course(graphTheory)?.file.exams.isEmpty == true)
    }

    @Test func thePanelOutsideCoursesNamesTheCoursesWithWaitingProposals() async throws {
        let workspace = try fixtureWorkspace()
        let course = try #require(workspace.course(graphTheory))
        var waiting = Chat(device: workspace.device, at: .now, title: "퀴즈 넣기")
        let add = ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(course: graphTheory, title: "퀴즈 1")))
        waiting.messages = [ChatMessage(role: .assistant, text: "", at: .now, proposals: [add])]
        try course.store.save(StoredDocument(new: waiting))

        let outside = ClaudeModel(workspace: workspace)
        await outside.load(nil)
        #expect(outside.waitingChats.isEmpty)
        #expect(
            outside.waitingCourses == [
                ClaudeModel.WaitingCourse(id: graphTheory, title: course.title, count: 1, accent: workspace.accent(graphTheory))
            ])
        #expect(outside.waitingCount == 1)

        let inside = ClaudeModel(workspace: workspace)
        await inside.load(course)
        #expect(inside.waitingCourses.isEmpty)
        #expect(inside.waitingCount == 1)
    }

    @Test func applyingAllRunsInTheAnswersOrder() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let exam = UUID()
        workspace.run(ExamAdd(id: exam, course: graphTheory, title: "퀴즈"))
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        let first = ActionProposal(
            command: ExamSet.command, input: try JSONValue(ExamSet(course: graphTheory, exam: exam, title: .set("첫째"))))
        let second = ActionProposal(
            command: ExamSet.command, input: try JSONValue(ExamSet(course: graphTheory, exam: exam, title: .set("둘째"))))
        let answer = open([first, second], in: model)
        model.applyAll(message: answer.id, course: course, confirmed: false)
        await model.applyTask?.value
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["둘째"])
    }

    // 제안은 main actor 밖에서 적용한다. 모두 적용을 누른 뒤 바로 돌아오고, 차례를 기다리는 제안은 dry run을 다시 돌리지
    // 않는다. 대화 파일은 끝나면 쓴다.
    @Test func proposalsApplyOutsideTheMainActorWithoutCheckingTheQueuedOnesAgain() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        let titles = (1...5).map { "퀴즈 \($0)" }
        let answer = open(
            try titles.map {
                ActionProposal(id: UUID(), command: ExamAdd.command, input: try JSONValue(ExamAdd(course: graphTheory, title: $0)))
            }, in: model)
        _ = model.page(try #require(model.chat))
        let described = model.described

        model.applyAll(message: answer.id, course: course, confirmed: false)
        #expect(workspace.course(graphTheory)?.file.exams.isEmpty == true)
        #expect(model.applying.count == 5)
        _ = model.page(try #require(model.chat))
        #expect(model.described == described)

        await model.applyTask?.value
        #expect(workspace.error == nil && model.status == "제안 5개를 적용했습니다")
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == titles)
        #expect(model.chat?.messages[1].proposals?.allSatisfy { $0.applied == true } == true)
        #expect(try course.store.chats().first?.model.messages[1].proposals?.allSatisfy { $0.applied == true } == true)
    }

    @Test func aSupersededProposalIsNotOffered() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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

    @Test func aProposalRejectedAndThenSupersededCanStillBeRestored() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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

    @Test func aProposalOnAnEarlierOneWaitsForIt() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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
        await model.applyTask?.value
        #expect(workspace.error?.contains("1번") == true)
        #expect(workspace.course(graphTheory)?.file.exams.isEmpty == true)

        model.apply(message: answer.id, index: 0, course: course, confirmed: false)
        await model.applyTask?.value
        page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        #expect(page.contains("folio://action/apply/\(answer.id)/1"))
        model.apply(message: answer.id, index: 1, course: course, confirmed: false)
        await model.applyTask?.value
        #expect(workspace.course(graphTheory)?.file.exams.map(\.title) == ["쪽지 시험"])
    }

    @Test func aProposalOnARefusedOneIsBlocked() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let exam = UUID()
        workspace.run(ExamAdd(id: exam, course: graphTheory, title: "퀴즈"))
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        let add = ActionProposal(command: ExamAdd.command, input: try JSONValue(ExamAdd(id: exam, course: graphTheory, title: "또 퀴즈")))
        let rename = ActionProposal(
            command: ExamSet.command, input: try JSONValue(ExamSet(course: graphTheory, exam: UUID(), title: .set("x"))), after: [0])
        let answer = open([add, rename], in: model)
        let page = ClaudeModel.html(try #require(model.chat), describe: model.describe)
        #expect(page.contains("적용할 수 없어 함께 막혔습니다"))
        #expect(ClaudeModel.offered(answer, superseded: [], describe: model.describe).isEmpty)
    }

    @Test func applyingAllRunsAnEditOfANoteMadeBeforeIt() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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
        await model.applyTask?.value
        #expect(model.chat?.messages[1].proposals?.allSatisfy { $0.applied == true } == true, "\(workspace.error ?? "")")
        let store = try #require(workspace.course(graphTheory)).store
        let text = try store.read(try #require(try store.note(id: note)))
        #expect(text.contains("첫 줄") && text.contains("덧붙인 줄"), "\(text)")
    }

    // 답을 쓰는 동안 페이지를 1초에 두 번 그리므로, 제안의 dry run은 폴더가 바뀔 때만 다시 계산해야 한다.
    @Test func proposalLinesAreWorkedOutOncePerFolderChange() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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
        await model.load(course)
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

    @Test func aSelectionAndDroppedFilesJoinTheContext() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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
        await model.load(nil)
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

    @Test func aProposalIsRejectedAndRestored() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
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

    struct Hall {
        let workspace: Workspace
        let model: ClaudeModel
        let course: LoadedCourse
        let note: UUID
        let theorem: UUID
        let asked = Asked()
    }

    // 그려 달라고 받은 그림이다.
    @MainActor final class Asked {
        var svgs: [String] = []
    }

    static let figure = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"/>"#

    // WebKit 없이 그린 한 쪽짜리 PDF다. 풀이집의 TeX이 이 파일을 넣어 컴파일하므로 실제로 열리는 PDF여야 한다.
    static func page() -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 40, height: 20)
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            return Data()
        }
        context.beginPDFPage(nil)
        context.stroke(box.insetBy(dx: 4, dy: 4))
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    // 정리 하나와 그림이 든 증명이 있는 정리 노트다. `translated`면 정리와 노트 제목을 영어로 옮겨 두어 증명 문제집을 바로
    // 만들 수 있다. 그림은 `draws`가 주는 PDF로 그린다. nil이면 그리지 못한 것이다.
    func hall(translated: Bool = true, draws pdf: Data? = ClaudeModelTests.page()) async throws -> Hall {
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
            > ![귀납 단계](assets/hall-proof.svg)
            >
            > $|X|$에 대한 귀납법으로 보인다.
            """
        let note = try #require(
            workspace.run(NoteAdd(course: graphTheory, title: "기말 02 Hall의 정리", kind: .unit, body: body, units: [unit]))?.made)
        let store = try #require(workspace.course(graphTheory)).store
        try FileManager.default.createDirectory(at: store.fileURL("Notes/assets"), withIntermediateDirectories: true)
        try store.writeText("Notes/assets/hall-proof.svg", text: Self.figure)
        let theorem = NoteTheorem.problemID(note: note, name: "Theorem 1 Hall")
        if translated {
            workspace.run(BookletTitle(course: graphTheory, note: note, title: "Final 02 Hall's Theorem"))
            workspace.run(BookletTheorems(course: graphTheory, note: note))
            workspace.run(
                ProblemEnglishWrite(
                    course: graphTheory, set: NoteTheorem.setID(note: note), problem: theorem, name: "Theorem 1 Hall's Theorem",
                    text: "If $|N(S)| \\ge |S|$ for every $S \\subseteq X$, some matching saturates $X$."))
        }
        #expect(workspace.error == nil)

        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        await model.load(course)
        let made = Hall(workspace: workspace, model: model, course: course, note: note, theorem: theorem)
        let asked = made.asked
        workspace.drawsFigure = { svg in
            asked.svgs.append(svg)
            return pdf
        }
        return made
    }

    func proofBooklet(_ h: Hall, id: UUID = UUID(), overwrite: Bool = false) throws -> ActionProposal {
        ActionProposal(
            id: id, command: BookletMake.command,
            input: try JSONValue(BookletMake(course: graphTheory, note: h.note, kind: .proof, overwrite: overwrite)))
    }

    // 빌드 폴더에 남은 풀이집의 `.tex`다.
    func solutionsTeX(_ h: Hall) throws -> String {
        let course = try #require(h.workspace.course(graphTheory))
        let booklet = try #require(course.file.booklet(note: h.note, kind: .proof))
        let files = ProblemCollectionFiles(
            store: course.store, file: course.file, semester: nil, author: "", problems: booklet.problems,
            edition: ProblemCollectionFiles.Edition(note: h.note, kind: .proof))
        return try String(contentsOf: files.solutionsTeX, encoding: .utf8)
    }

    // 승인한 문제집 제안은 액션을 그대로 돌리지 않는다. 앱은 액션 안에서 그림을 그리지 못하므로, 화면 밖에서 그림을 그리고
    // 빌드한 PDF를 넘겨 실행한다. 그 전에는 그림이 든 문제집이면 그릴 수 없다는 이유로 막혔다(#629).
    @Test func anApprovedBookletIsBuiltWithItsProofFigures() async throws {
        let h = try await hall()
        let id = UUID()
        let proposal = try proofBooklet(h, id: id)
        // 그릴 그림이 있어도 승인 전에 막혔다고 보이지 않는다.
        #expect(h.model.describe(proposal).refusal == nil)
        let answer = open([proposal], in: h.model)
        let ref = ProposalRef(message: answer.id, index: 0)
        #expect(h.model.page(try #require(h.model.chat)).contains("folio://action/apply/\(answer.id)/0"))

        h.model.apply(message: answer.id, index: 0, course: h.course, confirmed: false)
        // 빌드하는 동안 그 줄은 단추 대신 진행 중임을 보이고, 다시 눌러도 두 번 만들지 않는다.
        #expect(h.model.applying == [ref])
        let busy = h.model.page(try #require(h.model.chat))
        #expect(busy.contains(#"<span class="busy" style="--wait: "#) && busy.contains("적용하는 중</span>"))
        for gone in ["apply", "dismiss", "retry", "edit"] { #expect(!busy.contains("folio://action/\(gone)/"), "\(gone)") }
        #expect(busy.contains("folio://action/stop/\(answer.id)"))
        h.model.apply(message: answer.id, index: 0, course: h.course, confirmed: false)
        h.model.dismiss(message: answer.id, only: 0, to: true, course: h.course)
        try await until(within: .seconds(120)) { h.model.applying.isEmpty }

        #expect(h.asked.svgs == [Self.figure])
        #expect(h.workspace.error == nil && h.model.status?.hasPrefix("적용했습니다") == true)
        let applied = try #require(h.model.chat?.messages[1].proposals?[0])
        #expect(applied.applied == true && applied.dismissed != true && applied.failure == nil)
        // 제안의 ID는 과목 문서에 남아, 다른 기기가 같은 제안을 다시 적용하지 않는다.
        let file = try #require(h.workspace.course(graphTheory)?.file)
        #expect(file.hasApplied(id) && file.booklet(note: h.note, kind: .proof)?.problems == [h.theorem])
        #expect(file.materials.contains { $0.path == "Study/EC4207-기말 02 Hall의 정리-Proofs.pdf" })
        #expect(try solutionsTeX(h).contains("\\artfigure{art-\(h.theorem.uuidString)-proof-1.pdf}"))
        #expect(h.model.page(try #require(h.model.chat)).contains("적용함"))
    }

    // 적용을 멈추면 빌드한 PDF를 Study에 두지 않고, 제안은 실패가 아니라 다시 적용할 수 있는 채로 남는다. 멈추는 동안 대화의
    // 다른 단추는 꺼져 있다.
    @Test func stoppingAnApprovedBookletWritesNothing() async throws {
        let h = try await hall()
        let drawn = h.asked
        h.workspace.drawsFigure = { svg in
            drawn.svgs.append(svg)
            try? await Task.sleep(for: .seconds(60))
            return nil
        }
        let note = ActionProposal(command: NoteAdd.command, input: try JSONValue(NoteAdd(course: graphTheory, title: "제안 노트")))
        let answer = open([try proofBooklet(h), note], in: h.model)
        h.model.apply(message: answer.id, index: 0, course: h.course, confirmed: false)
        let chat = try #require(h.model.chat)
        try await until { !drawn.svgs.isEmpty }
        let busy = h.model.page(chat)
        #expect(busy.contains(#"<a class="yes disabled" aria-disabled="true">"#) && !busy.contains("folio://action/apply/"))

        h.model.handle(try #require(URL(string: "folio://action/stop/\(answer.id)")), course: h.course)
        #expect(h.workspace.job(.proposals(chat: chat.id))?.stopping == true)
        try await until { h.model.applying.isEmpty }
        let stopped = try #require(h.model.chat?.messages[1].proposals?[0])
        #expect(stopped.applied != true && stopped.failure == nil && h.workspace.error == nil)
        #expect(h.model.status == "적용을 멈췄습니다")
        let file = try #require(h.workspace.course(graphTheory)?.file)
        #expect(file.booklets.isEmpty && !file.materials.contains { $0.path.hasPrefix("Study/") })
        #expect(h.model.page(try #require(h.model.chat)).contains("folio://action/apply/\(answer.id)/0"))
    }

    // 하나씩 그리지 못한 그림은 빼고 만들되, 어느 문제의 그림이 빠졌는지 알린다. 그림 없는 문제집이 성공으로만 보이면 빠진
    // 것을 PDF를 열어 봐야 안다.
    @Test func aFigureTheAppCannotDrawIsLeftOutAndNamed() async throws {
        let h = try await hall(draws: nil)
        let answer = open([try proofBooklet(h)], in: h.model)
        h.model.apply(message: answer.id, index: 0, course: h.course, confirmed: false)
        await h.model.applyTask?.value
        try await until(within: .seconds(120)) { h.model.applying.isEmpty }
        #expect(h.model.chat?.messages[1].proposals?[0].applied == true)
        let told = try #require(h.workspace.error)
        #expect(told.contains("1개") && told.contains("기말 02 Hall의 정리 Theorem 1 Hall"), "\(told)")
        #expect(try !solutionsTeX(h).contains("\\artfigure{art-"))
    }

    // 그릴 수 없다는 것 말고 다른 거절은 승인 전에 그대로 보이고, 승인해도 빌드하지 않고 그 이유를 남긴다.
    @Test func aBookletProposalIsStillRefusedForOtherReasons() async throws {
        let h = try await hall(translated: false)
        let untranslated = try proofBooklet(h)
        #expect(h.model.describe(untranslated).refusal?.contains("영어로 옮기지 않았습니다") == true)
        let answer = open([untranslated], in: h.model)
        #expect(!h.model.page(try #require(h.model.chat)).contains("folio://action/apply/"))
        h.model.apply(message: answer.id, index: 0, course: h.course, confirmed: false)
        await h.model.applyTask?.value
        try await until { h.model.applying.isEmpty }
        let refused = try #require(h.model.chat?.messages[1].proposals?[0])
        #expect(refused.applied != true && refused.failure?.contains("영어로 옮기지 않았습니다") == true)
        #expect(h.asked.svgs.isEmpty && h.workspace.course(graphTheory)?.file.booklets.isEmpty == true)

        // 손으로 만든 같은 이름의 PDF는 덮어쓰라고 한 제안만 바꾼다.
        let made = try await hall()
        try FileManager.default.createDirectory(at: made.course.store.fileURL("Study"), withIntermediateDirectories: true)
        try Data("%PDF by hand".utf8).write(to: made.course.store.fileURL("Study/EC4207-기말 02 Hall의 정리-Proofs.pdf"))
        #expect(made.model.describe(try proofBooklet(made)).refusal?.contains("Folio가 만든 것이 아니라서") == true)
        #expect(made.model.describe(try proofBooklet(made, overwrite: true)).refusal == nil)

        // 빌드하지 않은 액션을 앱이 그대로 돌리면 액션이 거절한다. 그릴 수 없는 곳에서 직접 빌드하지 않는다는 규칙은 그대로다.
        #expect(throws: ActionError.self) {
            _ = try made.workspace.runThrowing(BookletMake(course: graphTheory, note: made.note, kind: .proof))
        }
    }

    // 모두 적용은 답의 차례대로 한다. 문제집을 만드는 제안은 앞의 제안을 실행한 뒤에 빌드하고, 그동안 그 제안과 뒤의 제안이
    // 차례를 기다린다. 과목의 연습 문제집(`problem collect`)도 다시 그린 문제 그림을 넣는다.
    @Test func applyingAllBuildsACollectionInItsTurn() async throws {
        let h = try await hall()
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 20"><rect class="ink" width="20" height="20"/></svg>"#
        let set = UUID()
        let problem = Problem(number: "1", text: "Prove it.")
        h.workspace.run(ProblemSetAdd(id: set, course: graphTheory, title: "Exercise 1", problems: [problem]))
        h.workspace.run(ProblemFigureWrite(course: graphTheory, set: set, number: "1", figure: svg))
        #expect(h.workspace.error == nil)
        func proposal(_ action: some Action) throws -> ActionProposal {
            ActionProposal(id: UUID(), command: type(of: action).command, input: try JSONValue(action))
        }
        let answer = open(
            [
                try proposal(ExamAdd(course: graphTheory, title: "앞 제안")),
                try proposal(ProblemCollectionBuild(course: graphTheory, sets: [set])),
                try proposal(ExamAdd(course: graphTheory, title: "뒤 제안")),
            ], in: h.model)
        #expect(ClaudeModel.offered(answer, superseded: [], describe: h.model.describe) == [0, 1, 2])

        h.model.applyAll(message: answer.id, course: h.course, confirmed: false)
        try await until(within: .seconds(60)) { h.workspace.course(graphTheory)?.file.exams.map(\.title) == ["앞 제안"] }
        #expect(h.model.applying == [ProposalRef(message: answer.id, index: 1), ProposalRef(message: answer.id, index: 2)])
        let busy = h.model.page(try #require(h.model.chat))
        #expect(!busy.contains("folio://action/applyall/") && !busy.contains("folio://action/dismissall/"))
        // 차례를 기다리는 제안을 그사이 따로 적용하거나, 모두 적용을 다시 눌러도 두 번 실행하지 않는다.
        h.model.apply(message: answer.id, index: 2, course: h.course, confirmed: false)
        h.model.applyAll(message: answer.id, course: h.course, confirmed: false)
        #expect(h.workspace.course(graphTheory)?.file.exams.count == 1)
        await h.model.applyTask?.value

        #expect(h.workspace.error == nil && h.model.status == "제안 3개를 적용했습니다")
        #expect(h.model.chat?.messages[1].proposals?.allSatisfy { $0.applied == true } == true)
        #expect(h.workspace.course(graphTheory)?.file.exams.map(\.title) == ["앞 제안", "뒤 제안"])
        #expect(h.asked.svgs.count == 1 && h.asked.svgs.first?.contains("<rect") == true)
        let course = try #require(h.workspace.course(graphTheory))
        let files = ProblemCollectionFiles(store: course.store, file: course.file, semester: nil, author: "", sets: [set])
        #expect(try String(contentsOf: files.problemsTeX, encoding: .utf8).contains("\\artfigure{art-\(problem.id.uuidString).pdf}"))
    }

    @Test func aChatIsRenamedAndRemoved() async throws {
        let workspace = try fixtureWorkspace()
        let model = ClaudeModel(workspace: workspace)
        let course = try #require(workspace.course(graphTheory))
        var chat = Chat(device: workspace.device, at: .now, title: "매칭")
        chat.messages = [ChatMessage(role: .user, text: "질문", at: .now), ChatMessage(role: .assistant, text: "답", at: .now)]
        try course.store.save(StoredDocument(new: chat))
        await model.load(course)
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
    var picksModel: Bool { true }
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
    var picksModel: Bool { true }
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
