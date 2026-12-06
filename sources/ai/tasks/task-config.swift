import FolioDomain
import Foundation

public struct TaskConfig: Codable, Sendable, Equatable {
    public var model: String
    public var effort: Effort
    public var maxTokens: Int

    public init(model: String, effort: Effort, maxTokens: Int) {
        self.model = model
        self.effort = effort
        self.maxTokens = maxTokens
    }

    public static func defaults(for task: ClaudeTask) -> TaskConfig { config(TaskModel.defaults(for: task), task) }

    // 모델과 effort는 사용자가 고르고(`Settings.models`), 출력 길이만 작업이 정한다.
    public static func table(_ settings: Settings) -> [ClaudeTask: TaskConfig] {
        Dictionary(
            uniqueKeysWithValues: ClaudeTask.allCases.map { ($0, config(settings.model(for: $0), $0, fallback: settings.defaultModel)) })
    }

    // 모델을 고르지 않은 작업은 모델이 비어 있다. 요청을 만들 때 `ClaudeError.noModel`로 막는다.
    static func config(_ chosen: TaskModel, _ task: ClaudeTask, fallback: String? = nil) -> TaskConfig {
        TaskConfig(model: chosen.model ?? fallback ?? "", effort: chosen.effort, maxTokens: maxTokens(task))
    }

    static func maxTokens(_ task: ClaudeTask) -> Int {
        switch task {
        case .classifyFile, .extractAssignment, .problemEnglish: 4_000
        case .sameAnswer: 1_000
        // 시험지 한 부의 문제를 모두 옮겨 쓰거나, 문제집 한 벌(문제 10~20개, 문제 하나에 500 token 안팎)의 판정과 피드백을 한 답에 쓴다.
        case .extractProblems, .problemSheet, .collectionGrading: 32_000
        // 107쪽 덱이면 쪽 글만 약 20k token이고, 답은 경계 목록이다.
        case .lectureSections: 8_000
        // 그래프 그림 하나의 SVG는 좌표와 마무리 전의 스타일까지 4k token 안팎이고, 문제 그림과 풀이용 그림, 풀이를 함께 쓴다.
        case .problemArt: 24_000
        case .chat, .reviewNoteDraft, .examSummaryDraft, .cardSuggestions, .extractGradingPolicy, .examPlan, .widget, .grading: 16_000
        }
    }

    var supportsFallback: Bool { model.hasPrefix("claude-opus") }
}
