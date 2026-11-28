import Foundation

public enum ProblemSource: String, Codable, Sendable, CaseIterable {
    case pastExam = "past_exam"
    case textbook
    case exercise
    case assignment
    case claude
    // 정리 노트의 정리류 블록에서 온 증명 문제다. 묶음은 노트마다 하나이고 `ProblemSet.noteId`가 그 노트다.
    case note

    // 사용자가 묶음을 만들 때 고르는 출처다. Claude가 쓴 문제지와 노트의 정리 묶음은 앱이 만든다.
    public static let chosenByHand: [ProblemSource] = [.pastExam, .textbook, .exercise, .assignment]
}
