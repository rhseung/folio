import FolioDomain
import SwiftUI

// 모델 탭은 작업을 쓰임새로 묶어 보인다. 묶음마다 알맞은 모델의 크기가 비슷해서 한 묶음을 함께 훑으며 고르게 한다.
enum ModelTaskGroup: CaseIterable {
    case writing, problems, reading

    var label: String {
        switch self {
        case .writing: String(localized: .modelGroupWriting)
        case .problems: String(localized: .modelGroupProblems)
        case .reading: String(localized: .modelGroupReading)
        }
    }

    var tasks: [ClaudeTask] {
        switch self {
        case .writing: [.chat, .reviewNoteDraft, .examSummaryDraft, .cardSuggestions, .examPlan, .widget]
        case .problems: [.grading, .collectionGrading, .sameAnswer, .extractProblems, .problemSheet, .problemArt, .problemEnglish]
        case .reading: [.classifyFile, .extractAssignment, .extractGradingPolicy, .lectureSections]
        }
    }
}
