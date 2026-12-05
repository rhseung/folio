import FolioDomain
import SwiftUI

extension ClaudeTask {
    var label: String {
        switch self {
        case .chat: String(localized: .modelTaskChat)
        case .reviewNoteDraft: String(localized: .modelTaskReviewNoteDraft)
        case .examSummaryDraft: String(localized: .modelTaskExamSummaryDraft)
        case .cardSuggestions: String(localized: .modelTaskCardSuggestions)
        case .grading: String(localized: .modelTaskGrading)
        case .collectionGrading: String(localized: .modelTaskCollectionGrading)
        case .sameAnswer: String(localized: .modelTaskSameAnswer)
        case .extractProblems: String(localized: .modelTaskExtractProblems)
        case .problemSheet: String(localized: .modelTaskProblemSheet)
        case .problemArt: String(localized: .modelTaskProblemArt)
        case .problemEnglish: String(localized: .modelTaskProblemEnglish)
        case .classifyFile: String(localized: .modelTaskClassifyFile)
        case .extractAssignment: String(localized: .modelTaskExtractAssignment)
        case .extractGradingPolicy: String(localized: .modelTaskExtractGradingPolicy)
        case .examPlan: String(localized: .modelTaskExamPlan)
        case .widget: String(localized: .modelTaskWidget)
        case .lectureSections: String(localized: .modelTaskLectureSections)
        }
    }
}

extension Effort {
    var label: String {
        switch self {
        case .low: String(localized: .modelEffortLow)
        case .medium: String(localized: .modelEffortMedium)
        case .high: String(localized: .modelEffortHigh)
        case .xhigh: String(localized: .modelEffortXhigh)
        case .max: String(localized: .modelEffortMax)
        }
    }
}
