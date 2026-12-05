import Foundation

// 작업 하나에 쓰는 모델과 effort다. 사용자가 설정의 모델 탭에서 작업마다 고르고 `settings.json`의 `models`에 남는다.
public struct TaskModel: Codable, Sendable, Hashable {
    public var model: String
    public var effort: Effort

    public init(model: String, effort: Effort) {
        self.model = model
        self.effort = effort
    }

    static let large = "claude-opus-5-5"
    static let small = "claude-haiku-5-5"

    public static func defaults(for task: ClaudeTask) -> TaskModel {
        switch task {
        case .classifyFile, .extractAssignment: TaskModel(model: small, effort: .low)
        // 단답 두 개가 같은 답인지만 묻는다.
        case .sameAnswer: TaskModel(model: small, effort: .low)
        // 모든 쪽의 글을 읽는다. low에서 작은 모델은 경계 몇 개를 한 슬라이드씩 어긋나게 잡았고, medium에서는 큰 모델과 같은
        // 경계를 30분의 1 비용으로 잡았다.
        case .lectureSections: TaskModel(model: small, effort: .medium)
        case .grading, .collectionGrading: TaskModel(model: large, effort: .high)
        // 정리 하나의 진술과 이름, 또는 노트의 제목을 그대로 옮긴다. 풀 것이 없어 effort는 낮게 두고, 수학 글의 낱말을 고르는 일이라 큰
        // 모델에 둔다.
        case .problemEnglish: TaskModel(model: large, effort: .low)
        case .chat, .reviewNoteDraft, .examSummaryDraft, .cardSuggestions, .extractGradingPolicy, .examPlan, .widget, .extractProblems,
            .problemSheet, .problemArt:
            TaskModel(model: large, effort: .medium)
        }
    }

    public static var defaultTable: [String: TaskModel] {
        Dictionary(uniqueKeysWithValues: ClaudeTask.allCases.map { ($0.rawValue, defaults(for: $0)) })
    }
}
