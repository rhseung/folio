import FolioCore
import FolioDomain
import Foundation
import Testing

@testable import FolioAI

struct UsageSummaryTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .gmt
        return c
    }
    func day(_ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)) ?? .distantPast
    }
    func page(_ json: String, refreshed: Date? = nil) throws -> AdminAPI.Page {
        guard case .array(let rows) = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)) else { return AdminAPI.Page() }
        return AdminAPI.Page(rows: rows, refreshedAt: refreshed)
    }

    @Test func periodsCoverWholeDaysAndComparableSpans() {
        let now = day(12, 7)
        let month = UsageSummary.Period.thisMonth.range(now: now, calendar: calendar)
        #expect(month.start == day(12, 1, hour: 0) && month.end == day(12, 31, hour: 0).addingTimeInterval(86_400))
        // 끝나지 않은 달은 지난달의 같은 날(7일)까지와 견준다.
        let before = UsageSummary.Period.thisMonth.previous(now: now, calendar: calendar)
        #expect(before.start == day(11, 1, hour: 0) && before.end == day(11, 8, hour: 0))
        let last = UsageSummary.Period.lastMonth.range(now: now, calendar: calendar)
        #expect(last.start == day(11, 1, hour: 0) && last.end == day(12, 1, hour: 0))
        let thirty = UsageSummary.Period.last30.range(now: now, calendar: calendar)
        #expect(thirty.end == day(12, 8, hour: 0) && thirty.start == day(11, 8, hour: 0))
    }

    @Test func theDeviceLogIsCountedInTokens() {
        let a = APIUsageEvent(
            task: .chat, model: "model-a",
            usage: Usage(input_tokens: 100, output_tokens: 50, cache_creation_input_tokens: 200, cache_read_input_tokens: 650))
        let b = APIUsageEvent(task: .grading, model: "model-b", usage: Usage(input_tokens: 10, output_tokens: 5))
        let summary = UsageSummary.local(
            [(day(12, 1), a), (day(12, 1, hour: 20), b), (day(12, 3), a), (day(11, 2), a), (day(11, 20), a)],
            from: day(12, 1, hour: 0), to: day(12, 8, hour: 0), previous: (day(11, 1, hour: 0), day(11, 8, hour: 0)), calendar: calendar)
        #expect(summary.unit == .tokens && summary.total == 2_015 && summary.tokens == 2_015 && summary.requests == 3)
        #expect(summary.days.map(\.total) == [1_015, 1_000] && summary.days[0].parts.map(\.id) == ["model-a", "model-b"])
        #expect(summary.models == [.init(id: "model-a", value: 2_000), .init(id: "model-b", value: 15)])
        #expect(summary.kinds == [.input: 210, .cacheWrite: 400, .cacheRead: 1_300, .output: 105])
        // 입력 1,910 가운데 1,300을 캐시에서 읽었다.
        #expect(abs((summary.cacheReadShare ?? 0) - 1_300.0 / 1_910.0) < 1e-12)
        // 앞 기간에는 11월 2일의 한 번만 든다.
        #expect(summary.previous == 1_000 && summary.tasks == [.chat: 2_000, .grading: 15])
    }

    @Test func billedAmountsAreCentsFromTheAPI() throws {
        let daily = try page(
            #"""
            [{"starting_at":"2026-12-01T00:00:00Z","group":{"model":"model-a"},"cost":{"amount":"300.000000"}},
             {"starting_at":"2026-12-01T00:00:00Z","group":{"model":"model-b"},"cost":{"amount":"20.500000"}},
             {"starting_at":"2026-12-07T00:00:00Z","group":{"model":"model-a"},"cost":{"amount":"100.000000"}}]
            """#, refreshed: day(12, 7, hour: 9))
        let kinds = try page(
            #"""
            [{"group":{"token_type":"uncached_input_tokens"},"cost":{"amount":"100"}},
             {"group":{"token_type":"cache_creation.ephemeral_5m_input_tokens"},"cost":{"amount":"40"}},
             {"group":{"token_type":"cache_creation.ephemeral_1h_input_tokens"},"cost":{"amount":"10"}},
             {"group":{"token_type":"cache_read_input_tokens"},"cost":{"amount":"70.5"}},
             {"group":{"token_type":"output_tokens"},"cost":{"amount":"200"}}]
            """#)
        let usage = try page(
            #"[{"usage":{"uncached_input_tokens":1000,"cache_creation":{"ephemeral_1h_input_tokens":100,"ephemeral_5m_input_tokens":400},"cache_read_input_tokens":8500,"output_tokens":500,"total_tokens":10500,"requests":42}}]"#
        )
        let organization = try page(#"[{"cost":{"amount":"840.000000"}}]"#)
        let previous = try page(#"[{"cost":{"amount":"210.250000"}}]"#)
        let summary = UsageSummary.billed(
            daily: daily, kinds: kinds, usage: usage, organization: organization, previous: previous, from: day(12, 1, hour: 0),
            to: day(12, 31, hour: 0).addingTimeInterval(86_400))
        #expect(summary.unit == .cents && summary.total == 420.5 && summary.organization == 840 && summary.previous == 210.25)
        #expect(summary.models.map(\.id) == ["model-a", "model-b"] && summary.days.map(\.total) == [320.5, 100])
        // 집계가 12월 7일 09시까지만 왔으므로 7일은 아직 모자란 날이다.
        #expect(summary.days.map(\.partial) == [false, true])
        #expect(summary.kinds == [.input: 100, .cacheWrite: 50, .cacheRead: 70.5, .output: 200])
        #expect(summary.requests == 42 && summary.tokens == 10_500 && summary.cacheReadShare == 0.85)
        // 7일 동안 420.5센트면 하루 약 60센트이고, 31일 달이면 그 31배다.
        let now = day(12, 7)
        let average = try #require(summary.dailyAverage(now: now, calendar: calendar))
        #expect(abs(average - 420.5 / 7) < 1e-9 && abs((summary.projection(now: now, calendar: calendar) ?? 0) - 420.5 / 7 * 31) < 1e-9)
        // 끝난 기간에는 예상이 없다.
        #expect(summary.projection(now: day(12, 7).addingTimeInterval(86_400 * 40), calendar: calendar) == nil)
    }
}

// `StubProtocol`의 응답은 하나뿐이라, 같은 가짜 네트워크를 쓰는 테스트는 차례로 도는 한 묶음에 둔다.
extension APIProviderTests {
    func api() -> AdminAPI {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return AdminAPI(key: { "sk-ant-admin-test" }, session: URLSession(configuration: config))
    }

    @Test func aReportIsAskedWithTheDocumentedQueryAndHeaders() async throws {
        StubProtocol.reply = (
            200,
            Data(
                #"{"data":[{"cost":{"amount":"12.000000"}}],"has_more":false,"next_page":null,"data_refreshed_at":"2026-12-07T08:00:00Z"}"#
                    .utf8)
        )
        let start = Date(timeIntervalSince1970: 1_796_083_200), end = start.addingTimeInterval(86_400 * 7)
        let page = try await api().rows(.cost, from: start, to: end, daily: true, groupBy: ["model"], apiKey: "apikey_1")
        #expect(page.rows.count == 1 && page.refreshedAt == AdminAPI.date("2026-12-07T08:00:00Z"))
        let url = try #require(StubProtocol.captured?.url)
        let query = Dictionary(
            (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }
        ) { a, _ in a }
        #expect(url.path == "/v1/organizations/analytics/cost")
        #expect(query["time_bucket_width"] == "1d" && query["group_by[]"] == "model" && query["api_key_ids[]"] == "apikey_1")
        #expect(query["starting_at"] == ISO8601DateFormatter().string(from: start) && query["limit"] == "1000")
        #expect(StubProtocol.captured?.value(forHTTPHeaderField: "anthropic-beta") == "analytics-usage-cost-2026-08-24")
        #expect(StubProtocol.captured?.value(forHTTPHeaderField: "x-api-key") == "sk-ant-admin-test")
    }

    @Test func theFolioKeyIsFoundByTheEndOfItsHint() async throws {
        StubProtocol.reply = (
            200,
            Data(
                #"{"data":[{"id":"apikey_1","partial_key_hint":"sk-ant-api03-R2D...igAA"},{"id":"apikey_2","partial_key_hint":"sk-ant-api03-abc...7Q2f"},{"id":"apikey_3","partial_key_hint":null}],"has_more":false}"#
                    .utf8)
        )
        #expect(try await api().keyID(endingWith: "7Q2f") == "apikey_2")
        #expect(try await api().keyID(endingWith: "zzzz") == nil)
        StubProtocol.reply = (403, Data(#"{"type":"error"}"#.utf8))
        await #expect(throws: ClaudeError.self) { try await api().keyID(endingWith: "7Q2f") }
        #expect(AdminKeyStore.isAdminKey("sk-ant-admin01-abc") && !AdminKeyStore.isAdminKey("sk-ant-api03-abc"))
    }
}
