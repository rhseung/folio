import FolioCore
import FolioDomain
import Foundation
import Synchronization
import Testing

@testable import FolioAI

final class StubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var captured: URLRequest?
    nonisolated(unsafe) static var body: Data?
    nonisolated(unsafe) static var reply: (Int, Data) = (200, Data())

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.captured = request
        Self.body =
            request.httpBody
            ?? request.httpBodyStream.map { stream in
                stream.open()
                defer { stream.close() }
                var data = Data()
                var buffer = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable {
                    let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; data.append(buffer, count: n)
                }
                return data
            }
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.reply.0, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.reply.1)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

// API는 모델 없이 받지 않으므로, API 프로바이더를 쓰는 테스트는 모든 작업에 모델을 골라 둔다.
func chosen(_ provider: any ClaudeProvider, _ model: String = "claude-opus-5-5") -> ClaudeClient {
    var settings = Settings()
    settings.defaultModel = model
    return ClaudeClient(provider: provider, overrides: TaskConfig.table(settings))
}

@Suite(.serialized)
struct APIProviderTests {
    func provider() -> APIProvider {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return APIProvider(apiKey: { "sk-test" }, session: URLSession(configuration: config), maxRetries: 0)
    }

    @Test func sendsDocumentedHeadersAndBody() async throws {
        StubProtocol.reply = (
            200,
            Data(
                #"{"id":"msg_1","model":"claude-opus-5-5","content":[{"type":"thinking","thinking":""},{"type":"text","text":"안녕"}],"stop_reason":"end_turn","usage":{"input_tokens":12,"output_tokens":3,"cache_read_input_tokens":100}}"#
                    .utf8)
        )
        let client = chosen(provider())
        let png = Data([0x89, 0x50, 0x4E, 0x47])
        let response = try await client.text(
            .chat, system: [.text("과목 요약", cache: true)],
            messages: [Message(role: .user, content: [.image(png, mediaType: "image/png"), .text("질문")])])
        #expect(response.text == "안녕")
        #expect(response.usage.cache_read_input_tokens == 100)

        let r = try #require(StubProtocol.captured)
        #expect(r.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(r.value(forHTTPHeaderField: "x-api-key") == "sk-test")
        #expect(r.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(r.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")

        let body = try JSONDecoder().decode(JSONValue.self, from: try #require(StubProtocol.body))
        #expect(body["model"] == .string("claude-opus-5-5"))
        #expect(body["fallbacks"] == .string("default"))
        #expect(body["output_config"]?["effort"] == .string("medium"))
        #expect(body["temperature"] == nil && body["thinking"] == nil)
        guard case .array(let system)? = body["system"], case .array(let messages)? = body["messages"],
            case .array(let content)? = messages.first?["content"]
        else { Issue.record("shape"); return }
        #expect(system.first?["cache_control"]?["type"] == .string("ephemeral"))
        #expect(content.first?["source"]?["data"] == .string(png.base64EncodedString()))
        #expect(content.first?["source"]?["media_type"] == .string("image/png"))
    }

    @Test func haikuTasksSkipTheFallback() async throws {
        StubProtocol.reply = (
            200,
            Data(
                #"{"id":"m","model":"claude-haiku-5-5","content":[{"type":"text","text":"{\"title\":\"HW5\",\"due\":null}"}],"stop_reason":"end_turn","usage":{"input_tokens":1,"output_tokens":1}}"#
                    .utf8)
        )
        let result = try await chosen(provider(), "claude-haiku-5-5").run(
            .extractAssignment, AssignmentExtraction.self, system: [], messages: [Message(role: .user, content: [.text("pdf")])])
        #expect(result == AssignmentExtraction(title: "HW5", due: nil))
        let body = try JSONDecoder().decode(JSONValue.self, from: try #require(StubProtocol.body))
        #expect(body["model"] == .string("claude-haiku-5-5") && body["fallbacks"] == nil)
        #expect(body["output_config"]?["format"]?["type"] == .string("json_schema"))
        #expect(StubProtocol.captured?.value(forHTTPHeaderField: "anthropic-beta") == nil)
    }

    @Test func aSpendLimitIsNotRetried() async {
        StubProtocol.reply = (
            429, Data(#"{"type":"error","error":{"type":"rate_limit_error","details":{"error_code":"enforced_spend_limit_reached"}}}"#.utf8)
        )
        // 다른 429라면 재시도하며 2초, 4초를 기다린다.
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let retrying = APIProvider(apiKey: { "sk-test" }, session: URLSession(configuration: config), maxRetries: 2)
        let started = Date()
        await #expect(throws: ClaudeError.spendLimit) {
            try await chosen(retrying).text(.chat, system: [], messages: [])
        }
        #expect(Date().timeIntervalSince(started) < 1)
        #expect(ClaudeError.from(status: 429, body: Data(#"{"type":"error"}"#.utf8)) == .http(status: 429, body: #"{"type":"error"}"#))
    }

    @Test func modelsComeFromTheAPIWithTheirCapabilities() async throws {
        func model(_ id: String, _ name: String, at: String, adaptive: Bool, efforts: [String]?) -> String {
            let levels = ["low", "medium", "high", "xhigh", "max"].map { #""\#($0)":{"supported":\#(efforts?.contains($0) == true)}"# }
            let effort = #"{"supported":\#(efforts != nil),\#(levels.joined(separator: ","))}"#
            return
                #"{"id":"\#(id)","display_name":"\#(name)","created_at":"\#(at)","capabilities":{"thinking":{"types":{"adaptive":{"supported":\#(adaptive)}}},"effort":\#(effort)}}"#
        }
        let rows = [
            model("claude-old-1", "Claude Old 1", at: "2025-01-01T00:00:00Z", adaptive: false, efforts: nil),
            model("claude-mid-2", "Claude Mid 2", at: "2026-01-01T00:00:00Z", adaptive: true, efforts: ["low", "medium", "high"]),
            model(
                "claude-new-3", "Claude New 3", at: "2026-06-01T00:00:00Z", adaptive: true,
                efforts: ["low", "medium", "high", "xhigh", "max"]),
        ]
        StubProtocol.reply = (200, Data(#"{"data":[\#(rows.joined(separator: ","))],"has_more":false,"last_id":"claude-new-3"}"#.utf8))
        let models = try await provider().models()
        #expect(StubProtocol.captured?.url?.absoluteString == "https://api.anthropic.com/v1/models?limit=1000")
        #expect(StubProtocol.captured?.value(forHTTPHeaderField: "x-api-key") == "sk-test")
        #expect(models.map(\.name) == ["Old 1", "Mid 2", "New 3"] && models.map(\.usable) == [false, true, true])
        #expect(models[1].efforts == [.low, .medium, .high])
        // 받지 않는 단계는 그 아래에서 가장 가까운 단계가 된다.
        #expect(models[1].effort(nearest: .max) == .high && models[1].effort(nearest: .low) == .low)
        #expect(ModelInfo(id: "x", name: "X", efforts: [.high, .max]).effort(nearest: .low) == .high)
        // 메뉴는 쓸 수 있는 모델을 새 것부터 보이고, 작업 표에 있는데 목록에 없거나 쓸 수 없는 모델은 뒤에 남긴다.
        #expect(
            ModelInfo.menu(models, chosen: ["claude-mid-2", "claude-gone-9"]).map(\.id) == [
                "claude-new-3", "claude-mid-2", "claude-gone-9",
            ])
        #expect(ModelInfo.menu([], chosen: ["claude-opus-5-5"]).map(\.name) == ["Opus 5.5"])

        let fake = FakeProvider(responses: [])
        let capped = ClaudeClient(
            provider: fake, overrides: [.chat: TaskConfig(model: "claude-mid-2", effort: .max, maxTokens: 100)], models: models)
        #expect(try capped.request(.chat, system: [], messages: []).output_config?.effort == .high)
    }

    @Test func httpErrorsSurfaceWithBody() async {
        StubProtocol.reply = (400, Data(#"{"type":"error"}"#.utf8))
        await #expect(throws: ClaudeError.http(status: 400, body: #"{"type":"error"}"#)) {
            try await chosen(provider()).text(.chat, system: [], messages: [])
        }
    }

    @Test func missingKey() async {
        let p = APIProvider(apiKey: { nil })
        await #expect(throws: ClaudeError.missingAPIKey) {
            try await p.send(try chosen(p).request(.chat, system: [], messages: []))
        }
    }
}

struct ClaudeClientTests {
    @Test func refusalAndTruncationNeverReturnContent() async {
        let refused = ClaudeClient(provider: FakeProvider(responses: [FakeProvider.reply("partial", stop: "refusal")]))
        await #expect(throws: ClaudeError.refused) { try await refused.text(.chat, system: [], messages: []) }
        let cut = ClaudeClient(provider: FakeProvider(responses: [FakeProvider.reply("half", stop: "max_tokens")]))
        await #expect(throws: ClaudeError.truncated) { try await cut.text(.chat, system: [], messages: []) }
    }

    @Test func schemaMismatchIsRetriedOnceThenReported() async throws {
        let good = #"{"verdict":"partial","reason":"method","feedback":["가정을 쓰세요."],"lines":[{"line":3,"note":"비약"}]}"#
        let fake = FakeProvider(responses: [FakeProvider.reply("not json"), FakeProvider.reply(good)])
        let result = try await ClaudeClient(provider: fake).gradeProblem(Problem(number: "1", text: "Q"), answer: "x")
        #expect(result.verdict == .partial && result.lines.first?.line == 3)
        #expect(await fake.requests.count == 2)
        #expect(await fake.requests.first?.output_config?.effort == .high)

        let bad = FakeProvider(responses: [FakeProvider.reply("nope"), FakeProvider.reply("still nope")])
        await #expect(throws: ClaudeError.self) {
            try await ClaudeClient(provider: bad).run(.grading, ProblemGrade.self, system: [], messages: [])
        }
    }

    @Test func usageIsReportedPerTask() async throws {
        let seen = UsageSink()
        let client = ClaudeClient(
            provider: FakeProvider(responses: [FakeProvider.reply("hi")]), onUsage: { e in Task { await seen.add(e) } })
        _ = try await client.text(.chat, system: [], messages: [])
        try await Task.sleep(for: .milliseconds(50))
        let events = await seen.events
        #expect(events.first?.task == .chat && events.first?.usage.totalTokens == 15)
    }

    @Test func overridesReplaceDefaults() async throws {
        let fake = FakeProvider(responses: [FakeProvider.reply("ok")])
        let client = ClaudeClient(provider: fake, overrides: [.chat: TaskConfig(model: "claude-haiku-5-5", effort: .low, maxTokens: 500)])
        _ = try await client.text(.chat, system: [], messages: [])
        let r = try #require(await fake.requests.first)
        #expect(r.model == "claude-haiku-5-5" && r.max_tokens == 500 && r.fallbacks == nil)
    }
}

actor UsageSink {
    var events: [APIUsageEvent] = []
    func add(_ e: APIUsageEvent) { events.append(e) }
}

struct ContextTests {
    @Test func dropsLaterTiersFirstAndCachesTheStablePart() {
        let items = [
            ContextItem(id: "s", title: "검색 결과", tier: .search, text: String(repeating: "가", count: 3000)),
            ContextItem(id: "c", title: "과목 요약", tier: .courseSummary, text: "그래프 이론"),
            ContextItem(id: "f", title: "현재 노트", tier: .focus, text: String(repeating: "나", count: 300)),
            ContextItem(id: "r", title: "규칙", tier: .userRules, text: "정의는 전제, 조건, 결론 순서로"),
        ]
        let built = ContextBuilder.build(items, budgetTokens: 200)
        #expect(built.included.map(\.id) == ["c", "r", "f"])
        #expect(built.dropped.map(\.id) == ["s"])
        guard case .text(let system, let cache)? = built.system.first else { Issue.record("no system"); return }
        #expect(cache && system.hasPrefix("<과목 요약>"))
        #expect(built.userBlocks.count == 1)
    }

    @Test func aNotesImagesFollowItsTextEachNamed() {
        let note = ContextItem(
            id: "n", title: "열린 노트: 9주차", tier: .focus, text: "![a](assets/a.jpg)",
            images: [.init(name: "a.jpg", data: Data([1])), .init(name: "b.jpg", data: Data([2]))])
        let built = ContextBuilder.build([note], budgetTokens: 10_000)
        #expect(
            built.userBlocks == [
                .text("<열린 노트: 9주차>\n![a](assets/a.jpg)\n</열린 노트: 9주차>"),
                .text("열린 노트: 9주차의 그림 a.jpg:"), .image(Data([1]), mediaType: "image/jpeg"),
                .text("열린 노트: 9주차의 그림 b.jpg:"), .image(Data([2]), mediaType: "image/jpeg"),
            ])
        #expect(ContextBuilder.estimate(note) == 5_006)
    }

    @Test func courseSummaryIsStable() {
        let device = UUID(), now = Date(timeIntervalSince1970: 0)
        var file = CourseFile(course: Course(device: device, at: now, title: "그래프 이론", memo: "증명 위주"))
        file.units = [Unit(device: device, at: now, title: "Matchings", order: 2), Unit(device: device, at: now, title: "Trees", order: 1)]
        let a = ContextBuilder.courseSummary(file, now: now)
        #expect(a.text == "과목: 그래프 이론\n단원:\n- Trees\n- Matchings\n메모:\n증명 위주")
        #expect(a == ContextBuilder.courseSummary(file, now: now))
    }

    @Test func theCapCountsEveryTokenButCacheReads() {
        let usage = Usage(input_tokens: 1_000, output_tokens: 100, cache_creation_input_tokens: 2_000, cache_read_input_tokens: 50_000)
        #expect(usage.freshTokens == 3_100 && usage.totalTokens == 53_100)
    }

    @Test func schemasRequireEveryPropertyAndForbidExtras() {
        for schema in [
            ProblemGrade.schema, ProblemDrafts.schema, CardDrafts.schema, SameAnswer.schema, FileClassification.schema,
            AssignmentExtraction.schema, GradingPolicyExtraction.schema,
        ] {
            #expect(schema["additionalProperties"] == .bool(false))
            guard case .object(let props)? = schema["properties"], case .array(let required)? = schema["required"] else {
                Issue.record("shape"); continue
            }
            #expect(Set(required) == Set(props.keys.map(JSONValue.string)))
        }
    }
}
// 같은 `StubProtocol`을 쓰므로 직렬 스위트 안에 둔다.
extension APIProviderTests {
    static func sse(_ events: [(String, String)]) -> Data {
        Data(events.map { "event: \($0.0)\ndata: \($0.1)\n\n" }.joined().utf8)
    }

    @Test func answersArriveAsTheyAreWrittenAndAddUpToTheSameResponse() async throws {
        StubProtocol.reply = (
            200,
            Self.sse([
                (
                    "message_start",
                    #"{"type":"message_start","message":{"id":"m1","model":"claude-opus-5-5","content":[],"stop_reason":null,"usage":{"input_tokens":30,"output_tokens":1,"cache_read_input_tokens":20}}}"#
                ),
                ("content_block_start", #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#),
                ("content_block_delta", #"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"시험을"}}"#),
                ("content_block_delta", #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"sig"}}"#),
                ("content_block_stop", #"{"type":"content_block_stop","index":0}"#),
                ("content_block_start", #"{"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}"#),
                ("ping", #"{"type":"ping"}"#),
                ("content_block_delta", #"{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"찾아"}}"#),
                ("content_block_delta", #"{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"볼게요"}}"#),
                ("content_block_stop", #"{"type":"content_block_stop","index":1}"#),
                (
                    "content_block_start",
                    #"{"type":"content_block_start","index":2,"content_block":{"type":"tool_use","id":"t1","name":"exam_list","input":{}}}"#
                ),
                (
                    "content_block_delta",
                    #"{"type":"content_block_delta","index":2,"delta":{"type":"input_json_delta","partial_json":"{\"course\":"}}"#
                ),
                (
                    "content_block_delta",
                    #"{"type":"content_block_delta","index":2,"delta":{"type":"input_json_delta","partial_json":"\"EC4207\"}"}}"#
                ),
                ("content_block_stop", #"{"type":"content_block_stop","index":2}"#),
                (
                    "content_block_start",
                    #"{"type":"content_block_start","index":3,"content_block":{"type":"tool_use","id":"t2","name":"today","input":{}}}"#
                ),
                ("content_block_stop", #"{"type":"content_block_stop","index":3}"#),
                ("message_delta", #"{"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":42}}"#),
                ("message_stop", #"{"type":"message_stop"}"#),
            ])
        )
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let provider = APIProvider(apiKey: { "sk-test" }, session: URLSession(configuration: config), maxRetries: 0)
        let events = Mutex<[StreamEvent]>([])
        let request = try chosen(provider).request(.chat, system: [], messages: [])
        let response = try await provider.send(request) { e in events.withLock { $0.append(e) } }

        #expect(
            events.withLock { $0 } == [
                .turn, .text("찾아"), .text("볼게요"), .tool("exam_list"), .toolInput(#"{"course":"#), .toolInput(#""EC4207"}"#),
                .tool("today"),
            ])
        #expect(response.text == "찾아볼게요")
        #expect(response.stop_reason == "tool_use")
        #expect(response.usage.input_tokens == 30 && response.usage.output_tokens == 42 && response.usage.cache_read_input_tokens == 20)
        #expect(response.content.compactMap(\.toolUse).map(\.input) == [["course": "EC4207"], [:]])
        let thinking = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(response.content[0]))
        #expect(thinking == ["type": "thinking", "thinking": "시험을", "signature": "sig"])
        let body = try JSONDecoder().decode(JSONValue.self, from: try #require(StubProtocol.body))
        #expect(body["stream"] == .bool(true))
    }

    @Test func anErrorInTheStreamSurfacesAsItsStatus() async {
        StubProtocol.reply = (
            200,
            Self.sse([
                (
                    "message_start",
                    #"{"type":"message_start","message":{"id":"m1","model":"claude-opus-5-5","content":[],"stop_reason":null,"usage":{"input_tokens":1,"output_tokens":1}}}"#
                ),
                ("error", #"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#),
            ])
        )
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let provider = APIProvider(apiKey: { "sk-test" }, session: URLSession(configuration: config), maxRetries: 0)
        await #expect(throws: ClaudeError.self) {
            _ = try await provider.send(try chosen(provider).request(.chat, system: [], messages: [])) { _ in }
        }
    }
}
