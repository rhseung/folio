import Foundation

// 작업 하나에 쓰는 모델과 effort다. 사용자가 설정의 모델 탭에서 작업마다 고르고 `settings.json`의 `models`에 남는다.
// 모델을 고르지 않은 작업은 기본 모델(`Settings.defaultModel`)을 따른다. 앱은 모델 ID를 적어 두지 않으므로 기본값에는 모델이 없다.
public struct TaskModel: Codable, Sendable, Hashable {
    public var model: String?
    public var effort: Effort

    public init(model: String? = nil, effort: Effort) {
        self.model = model
        self.effort = effort
    }

    public static func defaults(for task: ClaudeTask) -> TaskModel {
        switch task {
        // 읽어서 옮기거나 단답 두 개가 같은 답인지만 묻는다. 풀 것이 없다.
        case .classifyFile, .extractAssignment, .sameAnswer, .problemEnglish: TaskModel(effort: .low)
        case .grading, .collectionGrading: TaskModel(effort: .high)
        case .chat, .reviewNoteDraft, .examSummaryDraft, .cardSuggestions, .extractGradingPolicy, .examPlan, .widget, .extractProblems,
            .problemSheet, .problemArt, .lectureSections:
            TaskModel(effort: .medium)
        }
    }

    public static var defaultTable: [String: TaskModel] {
        Dictionary(uniqueKeysWithValues: ClaudeTask.allCases.map { ($0.rawValue, defaults(for: $0)) })
    }
}
