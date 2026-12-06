import FolioCore
import FolioDomain
import Foundation
import Synchronization
import Testing

@testable import FolioAI

struct ToolLoopTests {
    let device = UUID(), now = Date(timeIntervalSince1970: 1_800_000_000)

    final class Box: ToolBox, @unchecked Sendable {
        let tools = [ToolDefinition(name: "exam_list", description: "시험 목록", inputSchema: ["type": "object"])]
        let calls = Mutex<[String]>([])
        func call(_ name: String, input: JSONValue) -> ToolOutput {
            calls.withLock { $0.append(name) }
            return name == "exam_list" ? ToolOutput([.text("[{\"title\":\"중간고사\"}]")]) : .failure("없는 도구")
        }
        func proposals() -> [ActionProposal] { [ActionProposal(command: "exam add", input: ["title": "퀴즈"])] }
    }

    static func use(_ id: String, _ name: String, _ input: JSONValue = [:]) -> ContentBlock {
        .other(["type": "tool_use", "id": .string(id), "name": .string(name), "input": input])
    }

    @Test func toolCallsRunUntilTheAnswerEnds() async throws {
        let first = MessagesResponse(
            id: "1", model: "claude-opus-5-5", content: [.text("찾아볼게요"), Self.use("t1", "exam_list", ["course": "EC4207"])],
            stop_reason: "tool_use", usage: Usage(input_tokens: 100, output_tokens: 10, cache_read_input_tokens: 50))
        let second = MessagesResponse(
            id: "2", model: "claude-opus-5-5", content: [Self.use("t2", "nope")], stop_reason: "tool_use",
            usage: Usage(input_tokens: 120, output_tokens: 5))
        let fake = FakeProvider(responses: [first, second, FakeProvider.reply("중간고사가 있습니다")])
        let box = Box()
        let logged = Mutex<[APIUsageEvent]>([])
        let events = Mutex<[StreamEvent]>([])
        let client = ClaudeClient(provider: fake) { e in logged.withLock { $0.append(e) } }
        let chat = Chat(device: device, at: now, messages: [ChatMessage(role: .user, text: "시험 뭐 있어?", at: now)])

        let reply = try await client.reply(to: chat, context: ContextBuilder.build([], budgetTokens: 10), tools: box) { e in
            events.withLock { $0.append(e) }
        }
        #expect(reply.text == "중간고사가 있습니다")
        #expect(reply.proposals?.map(\.command) == ["exam add"])
        #expect(reply.usage.input_tokens == 230 && reply.usage.output_tokens == 20 && reply.usage.cache_read_input_tokens == 50)
        #expect(logged.withLock { $0.count } == 3)
        #expect(box.calls.withLock { $0 } == ["exam_list", "nope"])
        #expect(events.withLock { $0 }.filter { if case .tool = $0 { true } else { false } } == [.tool("exam_list"), .tool("nope")])

        let requests = await fake.requests
        #expect(requests.count == 3)
        #expect(requests[0].tools?.last?.cacheControl != nil)
        let last = requests[2].messages
        #expect(last.map(\.role) == [.user, .assistant, .user, .assistant, .user])
        #expect(last[2].content == [.toolResult(id: "t1", content: [.text("[{\"title\":\"중간고사\"}]")], isError: false)])
        // 캐시 지점은 이번 요청의 끝에만 있다. 앞 요청의 끝(`last[2]`)에 찍은 지점은 남지 않는다.
        #expect(last[4].content == [.toolResult(id: "t2", content: [.text("없는 도구")], isError: true, cache: true)])
        #expect(requests.allSatisfy { $0.messages.last?.content.last?.isCached == true })
        #expect(requests.allSatisfy { $0.cachePoints <= MessagesRequest.cacheLimit })

        let encoded = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(requests[0]))
        guard case .array(let sent)? = encoded["tools"] else { Issue.record("no tools"); return }
        #expect(sent.first?["input_schema"] != nil)
        let result = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(last[4].content[0]))
        #expect(
            result == [
                "type": "tool_result", "tool_use_id": "t2", "content": [["type": "text", "text": "없는 도구"]], "is_error": true,
                "cache_control": ["type": "ephemeral"],
            ])
    }

    // 지난 대화는 질문마다 같으므로 그 끝에 지점을 둔다. 과목 맥락과 도구 정의의 지점까지 네 개를 넘지 않는다.
    @Test func aLongChatCachesItsHistoryWithinTheLimit() async throws {
        let fake = FakeProvider(responses: [
            MessagesResponse(
                id: "1", model: "claude-opus-5-5", content: [Self.use("t1", "exam_list")], stop_reason: "tool_use",
                usage: Usage(input_tokens: 1, output_tokens: 1)),
            FakeProvider.reply("답"),
        ])
        let chat = Chat(
            device: device, at: now,
            messages: [
                ChatMessage(role: .user, text: "첫 질문", at: now), ChatMessage(role: .assistant, text: "첫 답", at: now),
                ChatMessage(role: .user, text: "둘째 질문", at: now),
            ])
        let rules = ContextItem(id: "rules", title: "규칙", tier: .userRules, text: "노트 규칙")
        _ = try await ClaudeClient(provider: fake).reply(
            to: chat, context: ContextBuilder.build([rules], budgetTokens: 1_000), tools: Box())
        let requests = await fake.requests
        for request in requests {
            #expect(request.messages[1].content.last?.isCached == true)
            #expect(request.cachePoints == MessagesRequest.cacheLimit)
        }
    }

    @Test func aRequestAlreadyAtTheLimitGetsNoMorePoints() {
        let blocks: [ContentBlock] = (0..<4).map { .text("\($0)", cache: true) }
        let request = MessagesRequest(
            model: "m", max_tokens: 1, system: blocks, messages: [Message(role: .user, content: [.text("q")])])
        #expect(request.cachePoints == MessagesRequest.cacheLimit)
    }

    @Test func withoutToolsTheRequestHasNone() async throws {
        let fake = FakeProvider(responses: [FakeProvider.reply("답")])
        let chat = Chat(device: device, at: now, messages: [ChatMessage(role: .user, text: "안녕", at: now)])
        let reply = try await ClaudeClient(provider: fake).reply(to: chat, context: ContextBuilder.build([], budgetTokens: 10))
        #expect(reply.proposals == nil)
        #expect(await fake.requests.first?.tools == nil)
    }

    // opus 5.5에서 입력 100,000토큰은 $0.40이다. 상한 $0.50이면 두 번째 요청 뒤($0.80)에 묻는다.
    static func costly(_ id: String) -> MessagesResponse {
        MessagesResponse(
            id: id, model: "claude-opus-5-5", content: [.text("더 볼게요"), use("t\(id)", "exam_list")], stop_reason: "tool_use",
            usage: Usage(input_tokens: 100_000, output_tokens: 0))
    }

    final class Seen: Sendable {
        let asked = Mutex<[Int]>([])
        let events = Mutex<[StreamEvent]>([])
        var spent: [Int] { events.withLock { $0 }.compactMap { if case .spent(let n) = $0 { n } else { nil } } }
    }

    func ask(_ fake: FakeProvider, _ box: Box, extend: Bool, _ seen: Seen) async throws -> MessagesResponse {
        let chat = Chat(device: device, at: now, messages: [ChatMessage(role: .user, text: "시험 뭐 있어?", at: now)])
        let budget = AnswerBudget(cap: 150_000) { spent in
            seen.asked.withLock { $0.append(spent) }
            return extend
        }
        return try await ClaudeClient(provider: fake).reply(
            to: chat, context: ContextBuilder.build([], budgetTokens: 10), tools: box, budget: budget
        ) { e in seen.events.withLock { $0.append(e) } }
    }

    @Test func overTheCapTheLoopStopsWhenTheUserDeclines() async throws {
        let fake = FakeProvider(responses: [Self.costly("1"), Self.costly("2"), Self.costly("3")])
        let (box, seen) = (Box(), Seen())
        let reply = try await ask(fake, box, extend: false, seen)
        #expect(reply.capped == true && reply.text == "더 볼게요")
        #expect(reply.proposals?.map(\.command) == ["exam add"])
        #expect(await fake.requests.count == 2)
        #expect(box.calls.withLock { $0 } == ["exam_list"])
        #expect(seen.asked.withLock { $0 } == [200_000] && seen.spent == [100_000, 200_000])
    }

    @Test func extendingRaisesTheCapByTheSameStep() async throws {
        let fake = FakeProvider(responses: [Self.costly("1"), Self.costly("2"), Self.costly("3"), FakeProvider.reply("끝")])
        let seen = Seen()
        let reply = try await ask(fake, Box(), extend: true, seen)
        #expect(reply.capped == nil && reply.text == "끝")
        // 20만에서 상한이 30만이 되고, 30만에서 다시 묻는다.
        #expect(seen.asked.withLock { $0 } == [200_000, 300_000])
        #expect(await fake.requests.count == 4)
    }

    @Test func withoutABudgetNoSpendingIsReported() async throws {
        let fake = FakeProvider(responses: [Self.costly("1"), FakeProvider.reply("끝")])
        let events = Mutex<[StreamEvent]>([])
        let chat = Chat(device: device, at: now, messages: [ChatMessage(role: .user, text: "안녕", at: now)])
        _ = try await ClaudeClient(provider: fake).reply(to: chat, context: ContextBuilder.build([], budgetTokens: 10), tools: Box()) {
            e in events.withLock { $0.append(e) }
        }
        #expect(!events.withLock { $0 }.contains { if case .spent = $0 { true } else { false } })
    }

    @Test func aChatCanUseAnotherModelThanItsTask() async throws {
        let fake = FakeProvider(responses: [FakeProvider.reply("답")])
        let chat = Chat(device: device, at: now, messages: [ChatMessage(role: .user, text: "안녕", at: now)])
        let client = ClaudeClient(provider: fake).choosing("claude-haiku-5-5", for: .chat)
        _ = try await client.reply(to: chat, context: ContextBuilder.build([], budgetTokens: 10))
        let sent = try #require(await fake.requests.first)
        #expect(sent.model == "claude-haiku-5-5" && sent.output_config?.effort == TaskModel.defaults(for: .chat).effort)
        #expect(ClaudeClient(provider: fake).choosing(nil, for: .chat).config(.chat) == TaskConfig.defaults(for: .chat))
    }

    // API는 모델 없이 받지 않고, 앱은 모델을 대신 정하지 않는다. 고르지 않은 작업은 보내기 전에 멈춘다.
    @Test func withoutAChosenModelNothingIsSent() async throws {
        let api = FakeProvider(responses: [FakeProvider.reply("답")], picksModel: false)
        await #expect(throws: ClaudeError.noModel) { try await ClaudeClient(provider: api).text(.chat, system: [], messages: []) }
        #expect(await api.requests.isEmpty)
        var settings = Settings()
        settings.defaultModel = "model-a"
        settings.models[ClaudeTask.grading.rawValue] = TaskModel(model: "model-b", effort: .high)
        let client = ClaudeClient(provider: api, overrides: TaskConfig.table(settings))
        _ = try await client.text(.chat, system: [], messages: [])
        #expect(await api.requests.first?.model == "model-a" && client.config(.grading).model == "model-b")
    }
}
