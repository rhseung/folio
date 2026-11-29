import FolioDomain
import Foundation

public struct TaskConfig: Codable, Sendable, Equatable {
    public var model: String
    public var effort: Effort
    public var maxTokens: Int

    public static let large = "claude-opus-5-5"
    public static let small = "claude-haiku-5-5"

    public static func defaults(for task: ClaudeTask) -> TaskConfig {
        switch task {
        case .classifyFile, .extractAssignment: TaskConfig(model: small, effort: .low, maxTokens: 4_000)
        // 단답 두 개가 같은 답인지만 묻는다.
        case .sameAnswer: TaskConfig(model: small, effort: .low, maxTokens: 1_000)
        // 시험지 한 부의 문제를 모두 옮겨 쓰므로 출력이 길다.
        case .extractProblems, .problemSheet: TaskConfig(model: large, effort: .medium, maxTokens: 32_000)
        // 모든 쪽의 글을 읽으므로 107쪽 덱이면 약 20k token이다. low에서 작은 모델은 경계 몇 개를 한 슬라이드씩
        // 어긋나게 잡았고, medium에서는 큰 모델과 같은 경계를 30분의 1 비용으로 잡았다.
        case .lectureSections: TaskConfig(model: small, effort: .medium, maxTokens: 8_000)
        case .grading: TaskConfig(model: large, effort: .high, maxTokens: 16_000)
        // 문제집 한 벌(문제 10~20개)의 판정과 피드백을 한 답에 쓴다. 문제 하나의 답은 500 token 안팎이다.
        case .collectionGrading: TaskConfig(model: large, effort: .high, maxTokens: 32_000)
        // 그래프 그림 하나의 SVG는 좌표와 마무리 전의 스타일까지 4k token 안팎이고, 문제 그림과 풀이용 그림, 풀이를 함께 쓴다.
        case .problemArt: TaskConfig(model: large, effort: .medium, maxTokens: 24_000)
        // 정리 하나의 진술과 이름, 또는 노트의 제목을 그대로 옮긴다. 풀 것이 없어 effort는 낮게 두고, 수학 글의 낱말을 고르는 일이라 큰
        // 모델에 둔다. 진술은 길어도 몇백 token이다.
        case .problemEnglish: TaskConfig(model: large, effort: .low, maxTokens: 4_000)
        case .chat, .reviewNoteDraft, .examSummaryDraft, .cardSuggestions, .extractGradingPolicy, .examPlan, .widget:
            TaskConfig(model: large, effort: .medium, maxTokens: 16_000)
        }
    }

    var supportsFallback: Bool { model.hasPrefix("claude-opus") }
}
