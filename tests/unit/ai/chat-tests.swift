import FolioDomain
import Foundation
import Testing

@testable import FolioAI

struct ChatTests {
    let device = UUID(), now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func panelContextKeepsSummaryAndRulesAndHonorsRemovals() {
        let file = CourseFile(course: Course(device: device, at: now, title: "선형대수학"))
        let noteID = UUID()
        let open = ContextBuilder.note(id: noteID, title: "3주차", path: "Notes/3주차.md", body: "고유값", open: true)
        let added = [
            ContextBuilder.note(id: noteID, title: "3주차", path: "Notes/3주차.md", body: "고유값", open: false),
            ContextBuilder.material(path: "Lectures/03_eigen.pdf", text: "Eigenvalues"),
        ]
        let items = ContextBuilder.chatItems(course: file, rules: "정의는 전제부터", openNote: open, added: added, removed: [], now: now)
        #expect(items.map(\.id) == ["course:\(file.course.id)", "rules", "note:\(noteID)", "material:Lectures/03_eigen.pdf"])
        #expect(items[2].tier == .focus)

        let fewer = ContextBuilder.chatItems(
            course: file, rules: "r", openNote: open, added: added, removed: ["material:Lectures/03_eigen.pdf"], now: now)
        #expect(fewer.map(\.id).contains("material:Lectures/03_eigen.pdf") == false)
        #expect(ContextBuilder.chatItems(course: file, rules: "r", openNote: nil, added: [], removed: [], now: now).count == 2)
    }

    @Test func thePanesComeFocusedFirstBeforeTheirNotes() throws {
        let file = CourseFile(course: Course(device: device, at: now, title: "그래프 이론"))
        let lecture = UUID(), note = UUID(), quiz = UUID()
        let item = try #require(
            ContextBuilder.panes([
                .init(address: "folio://material/\(lecture)", shows: "05_Matchings.pdf", focused: false),
                .init(address: "folio://note/\(note)", shows: "11-05(목) Matchings", focused: true),
                .init(address: "folio://course/\(quiz)/quiz", shows: nil, focused: false),
            ]))
        let lines = item.text.split(separator: "\n").dropFirst().map(String.init)
        #expect(
            lines == [
                "- [초점] 11-05(목) Matchings: folio://note/\(note)", "- 05_Matchings.pdf: folio://material/\(lecture)",
                "- (접힘) folio://course/\(quiz)/quiz",
            ])
        let open = ContextBuilder.note(id: note, title: "11-05(목) Matchings", path: "Notes/a.md", body: "매칭", open: true)
        let other = ContextBuilder.note(id: UUID(), title: "10-29(목) 정리", path: "Notes/b.md", body: "정리", open: true)
        let items = ContextBuilder.chatItems(
            course: file, rules: "r", panes: item, openNote: open, alsoOpen: [other, open], added: [],
            removed: [], now: now)
        #expect(items.map(\.id) == ["course:\(file.course.id)", "rules", "panes", open.id, other.id])
        #expect(ContextBuilder.panes([.init(address: "folio://note/\(note)", shows: "노트", focused: true)]) == nil)
    }

    @Test func aPageAskedAboutIsInFocusWithItsPicture() {
        let id = UUID()
        let image = ContextItem.Image(name: "05_Matchings.pdf p3.jpg", data: Data([0xFF, 0xD8]))
        let page = ContextBuilder.materialPage(id: id, path: "Lectures/05_Matchings.pdf", page: 3, text: "Hall's theorem", image: image)
        #expect(page.id == "material:Lectures/05_Matchings.pdf#page=3" && page.tier == .focus)
        #expect(page.text.contains("ID: \(id.uuidString)") && page.text.contains("쪽: 3") && page.text.hasSuffix("Hall's theorem"))
        #expect(page.images == [image])
        #expect(ContextBuilder.materialPage(id: id, path: "Lectures/05_Matchings.pdf", page: 4, text: "", image: nil).id != page.id)
    }

    @Test func aDisputedCardCarriesItsFacesAndTheJSONThatReplacesIt() throws {
        var claim = StudyCard(
            device: device, at: now, unitId: UUID(), kind: .trueFalse, front: "극대 매칭은 최대 매칭이다.", back: "더 큰 매칭이 있을 수 있다.", answer: false,
            source: .claude)
        claim.noteId = UUID()
        claim.noteSection = "헷갈리는 것 비교"
        claim.materialId = UUID()
        claim.page = 9
        let item = ContextBuilder.card(claim, unit: "매칭", note: "기말 02 Hall의 정리", source: "Lectures/05_Matchings.pdf")
        #expect(item.id == "card:\(claim.id)" && item.tier == .focus && item.title == "카드: 극대 매칭은 최대 매칭이다.")
        let lines = item.text.split(separator: "\n").map(String.init)
        for line in [
            "ID: \(claim.id.uuidString)", "형식: 참거짓", "단원: 매칭", "문장: 극대 매칭은 최대 매칭이다.", "답: 거짓", "이유: 더 큰 매칭이 있을 수 있다.",
            "이은 노트: 기말 02 Hall의 정리, 절: 헷갈리는 것 비교", "출처: Lectures/05_Matchings.pdf 9쪽",
        ] {
            #expect(lines.contains(line), "\(line)")
        }
        // 실린 JSON은 그대로 같은 카드로 읽힌다. 이은 노트와 출처도 함께 간다.
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(StudyCard.self, from: Data(try #require(lines.last).utf8)) == claim)

        // 앞뒤 카드는 앞과 뒤를 싣고, 긴 앞면은 이름에서 줄인다. 잇지 않은 노트와 출처는 적지 않는다.
        let term = StudyCard(device: device, at: now, unitId: UUID(), front: "이분 그래프에서 $X$를 포화하는 매칭이 있을 조건", back: "Hall의 조건")
        let plain = ContextBuilder.card(term, unit: nil, note: nil, source: nil)
        #expect(plain.title == "카드: 이분 그래프에서 $X$를 포화하는 매칭이 있…")
        #expect(plain.text.contains("형식: 앞뒤\n앞: 이분 그래프에서 $X$를 포화하는 매칭이 있을 조건\n뒤: Hall의 조건\n"))
        #expect(!plain.text.contains("단원:") && !plain.text.contains("이은 노트:") && !plain.text.contains("출처:"))
    }

    @Test func aNoteSectionIsInFocusUnderTheNoteAndItsHeading() {
        let id = UUID()
        let section = ContextBuilder.noteSection(
            id: id, title: "기말 02 Hall의 정리", path: "Notes/기말 02 Hall의 정리.md", section: "용어", body: "## 용어\n이웃 집합")
        #expect(section.title == "노트: 기말 02 Hall의 정리 › 용어" && section.tier == .focus)
        #expect(section.text == "경로: Notes/기말 02 Hall의 정리.md\nID: \(id.uuidString)\n절: 용어\n\n## 용어\n이웃 집합")
        // 같은 노트의 다른 절이나 노트 전체와 한 항목으로 합쳐지지 않는다.
        #expect(section.id != ContextBuilder.note(id: id, title: "", path: "", body: "", open: false).id)
    }

    @Test func replySendsHistoryAndPutsContextBeforeTheNewQuestion() async throws {
        let fake = FakeProvider(responses: [FakeProvider.reply("$\\lambda$ 는 고유값입니다")])
        let file = CourseFile(course: Course(device: device, at: now, title: "선형대수학"))
        let noteID = UUID()
        let open = ContextBuilder.note(id: noteID, title: "3주차", path: "Notes/09-15(월) 고유값 정리.md", body: "본문", open: true)
        let items = ContextBuilder.chatItems(course: file, rules: "규칙", openNote: open, added: [], removed: [], now: now)
        var chat = Chat(device: device, at: now)
        chat.messages = [
            ChatMessage(role: .user, text: "첫 질문", at: now),
            ChatMessage(role: .assistant, text: "첫 답", at: now),
            ChatMessage(role: .user, text: "고유값이 뭐야?", at: now),
        ]
        let response = try await ClaudeClient(provider: fake).reply(to: chat, context: ContextBuilder.build(items, budgetTokens: 1_000))
        #expect(response.text.contains("고유값"))

        let r = try #require(await fake.requests.first)
        #expect(r.model == TaskConfig.defaults(for: .chat).model)
        #expect(r.messages.map(\.role) == [.user, .assistant, .user])
        #expect(r.messages[0].content == [.text("첫 질문")])
        #expect(
            r.messages[2].content == [
                .text("<열린 노트: 3주차>\n경로: Notes/09-15(월) 고유값 정리.md\nID: \(noteID.uuidString)\n\n본문\n</열린 노트: 3주차>"),
                .text("고유값이 뭐야?"),
            ])
        guard case .text(let instructions, _)? = r.system?.first else { Issue.record("no instructions"); return }
        #expect(instructions.contains("Put the whole answer in your final message"))
        guard case .text(let stable, let cache)? = r.system?.last else { Issue.record("no system"); return }
        #expect(cache && stable.contains("과목: 선형대수학") && stable.contains("규칙"))
    }

    @Test func historyTellsWhatBecameOfEachProposal() async throws {
        let long = String(repeating: "가", count: 500)
        let proposals = [
            ActionProposal(command: "note write", input: .object(["note": .string("Notes/a.md"), "text": .string(long)])),
            ActionProposal(command: "note link", input: .object(["note": .string("n")]), applied: true),
            ActionProposal(command: "exam rm", input: .object(["exam": .string("e")]), failure: "시험 'e'을(를) 찾을 수 없습니다"),
        ]
        let fake = FakeProvider(responses: [FakeProvider.reply("답")])
        let chat = Chat(
            device: device, at: now,
            messages: [
                ChatMessage(role: .user, text: "써 줘", at: now),
                ChatMessage(role: .assistant, text: "제안했어요", at: now, proposals: proposals),
                ChatMessage(role: .user, text: "됐어?", at: now),
            ])
        _ = try await ClaudeClient(provider: fake).reply(to: chat, context: ContextBuilder.build([], budgetTokens: 10))
        let r = try #require(await fake.requests.first)
        guard case .text(let sent, _)? = r.messages[1].content.first else { Issue.record("no answer text"); return }
        #expect(sent.hasPrefix("제안했어요\n\n[Changes proposed in this answer]\n"))
        #expect(
            sent.contains(
                "- note write {\"note\":\"Notes/a.md\",\"text\":\"\(String(repeating: "가", count: 80))… (500 characters)\"}: not applied; the user has not approved it"
            ))
        #expect(sent.contains("- note link {\"note\":\"n\"}: applied"))
        #expect(sent.contains("- exam rm {\"exam\":\"e\"}: the user applied it and it failed: 시험 'e'을(를) 찾을 수 없습니다"))
        #expect(!sent.contains(long))
        #expect(ClaudeClient.history(ChatMessage(role: .assistant, text: "그냥 답", at: now)) == "그냥 답")
    }

    @Test func historySaysWhenAProposalWasRejected() {
        let rejected = ActionProposal(command: "note add", input: .object([:]), dismissed: true)
        let message = ChatMessage(role: .assistant, text: "답", at: .now, proposals: [rejected])
        #expect(ClaudeClient.history(message).contains("not applied; the user rejected it"))
    }

    @Test func historySaysWhichProposalsWereSuperseded() async throws {
        let first = ActionProposal(
            command: "note write", input: .object(["course": .string("c"), "note": .string("Notes/a.md"), "text": .string("1")]))
        var second = first
        second.input["text"] = .string("2")
        let fake = FakeProvider(responses: [FakeProvider.reply("답")])
        let chat = Chat(
            device: device, at: now,
            messages: [
                ChatMessage(role: .user, text: "써 줘", at: now),
                ChatMessage(role: .assistant, text: "하나", at: now, proposals: [first]),
                ChatMessage(role: .user, text: "다시", at: now),
                ChatMessage(role: .assistant, text: "둘", at: now, proposals: [second]),
                ChatMessage(role: .user, text: "됐어?", at: now),
            ])
        _ = try await ClaudeClient(provider: fake).reply(
            to: chat, context: ContextBuilder.build([], budgetTokens: 10),
            targets: ["note write": ProposalTarget(arguments: ["course", "note"], effect: .replaces(covers: []))])
        let r = try #require(await fake.requests.first)
        func sent(_ i: Int) -> String { if case .text(let t, _)? = r.messages[i].content.first { t } else { "" } }
        #expect(sent(1).hasSuffix(": not applied; superseded by a later proposal"))
        #expect(sent(3).hasSuffix(": not applied; the user has not approved it"))
    }

    @Test func replyNeedsAQuestion() async {
        let chat = Chat(device: device, at: now, messages: [ChatMessage(role: .assistant, text: "a", at: now)])
        await #expect(throws: ClaudeError.self) {
            try await ClaudeClient(provider: FakeProvider(responses: [])).reply(
                to: chat, context: ContextBuilder.build([], budgetTokens: 10))
        }
    }

    @Test func monthlyUsageSumsTokensAndCost() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let oct = calendar.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 23))!
        let nov = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 1))!
        let opus = APIUsageEvent(
            task: .chat, model: "claude-opus-5-5",
            usage: Usage(input_tokens: 1_000, output_tokens: 500, cache_creation_input_tokens: 2_000, cache_read_input_tokens: 10_000))
        let unknown = APIUsageEvent(task: .chat, model: "claude-unknown", usage: Usage(input_tokens: 7, output_tokens: 3))
        let months = APIUsageEvent.monthly([(oct, opus), (oct, opus), (nov, unknown)], calendar: calendar)
        #expect(months.map(\.month) == [11, 10])
        #expect(months[0] == MonthlyUsage(year: 2026, month: 11, requests: 1, inputTokens: 7, outputTokens: 3, cost: 0))
        #expect(months[1].requests == 2 && months[1].inputTokens == 26_000 && months[1].outputTokens == 1_000)
        // (1,000×4 + 500×20 + 2,000×4×1.25 + 10,000×0.2) / 1M = 요청당 0.026이다.
        #expect(abs(months[1].cost - 0.052) < 1e-12)
        // 값을 모르는 모델은 작업별 비용에 0으로도 들어가지 않는다.
        #expect(Array(months[1].tasks.keys) == [.chat] && abs((months[1].tasks[.chat] ?? 0) - 0.052) < 1e-12)
        #expect(months[0].tasks.isEmpty)
    }
}
