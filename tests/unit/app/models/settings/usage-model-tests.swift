import FolioAI
import FolioDomain
import Foundation
import Testing

@testable import Folio

@MainActor
struct UsageModelTests {
    @Test func aBilledSummaryReadsAsDollarsAndSharesOfTheLargest() throws {
        let model = UsageModel(workspace: try fixtureWorkspace())
        let start = Date(timeIntervalSince1970: 1_796_083_200)
        var summary = UsageSummary(unit: .cents, start: start, end: start.addingTimeInterval(86_400 * 31))
        summary.models = [.init(id: "claude-opus-5-5", value: 1_000), .init(id: "claude-haiku-5-5", value: 250)]
        summary.days = [.init(date: start, parts: summary.models, partial: true)]
        summary.kinds = [.input: 500, .output: 750]
        summary.tasks = [.chat: 90_000, .grading: 30_000]
        summary.organization = 2_500
        #expect(model.text(1_250, summary) == (12.5).formatted(.currency(code: "USD")))
        #expect(model.modelRows(summary).map(\.share) == [1, 0.25] && model.modelRows(summary).map(\.name) == ["Opus 5.5", "Haiku 5.5"])
        #expect(model.taskRows(summary).map(\.id) == ["chat", "grading"])
        #expect(model.kindRows(summary).map(\.share) == [0.4, 0, 0, 0.6])
        // 도표는 달러로 그린다.
        #expect(model.bars(summary).map(\.value) == [10, 2.5] && model.hasPartialDays(summary))
        #expect(model.organizationLine(summary)?.contains("50%") == true)
        summary.organization = nil
        #expect(model.organizationLine(summary) == "Folio의 키를 가려내지 못해 조직 전체를 보입니다")
    }

    // 관리자 키가 없으면 이 기기들의 기록에서 토큰으로 센다. 테스트 host는 이 Mac의 키를 읽지 않는다.
    @Test func withoutAnAdminKeyTheDeviceLogIsShown() async throws {
        let model = UsageModel(workspace: try fixtureWorkspace())
        await model.load()
        let summary = try #require(model.state.value)
        #expect(summary.unit == .tokens && model.failure == nil && model.source(summary) == "이 기기들의 기록")
        #expect(model.isEmpty(summary) && model.organizationLine(summary) == nil)
    }
}
