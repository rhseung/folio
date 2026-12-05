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

    var detail: String {
        switch self {
        case .chat: String(localized: .modelTaskChatDetail)
        case .reviewNoteDraft: String(localized: .modelTaskReviewNoteDraftDetail)
        case .examSummaryDraft: String(localized: .modelTaskExamSummaryDraftDetail)
        case .cardSuggestions: String(localized: .modelTaskCardSuggestionsDetail)
        case .grading: String(localized: .modelTaskGradingDetail)
        case .collectionGrading: String(localized: .modelTaskCollectionGradingDetail)
        case .sameAnswer: String(localized: .modelTaskSameAnswerDetail)
        case .extractProblems: String(localized: .modelTaskExtractProblemsDetail)
        case .problemSheet: String(localized: .modelTaskProblemSheetDetail)
        case .problemArt: String(localized: .modelTaskProblemArtDetail)
        case .problemEnglish: String(localized: .modelTaskProblemEnglishDetail)
        case .classifyFile: String(localized: .modelTaskClassifyFileDetail)
        case .extractAssignment: String(localized: .modelTaskExtractAssignmentDetail)
        case .extractGradingPolicy: String(localized: .modelTaskExtractGradingPolicyDetail)
        case .examPlan: String(localized: .modelTaskExamPlanDetail)
        case .widget: String(localized: .modelTaskWidgetDetail)
        case .lectureSections: String(localized: .modelTaskLectureSectionsDetail)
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
