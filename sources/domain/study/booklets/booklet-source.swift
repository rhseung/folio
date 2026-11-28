import Foundation

// 문제집의 재료다(#573 "문제는 문제집 PDF로만"). 사용자가 말한 재료는 그 과목의 과제, 족보, 렉처이고 처음부터 켜져 있다. 교수가 준
// 연습 문제도 과제처럼 그 과목의 문제라서 켜 둔다. 교재 연습은 문제가 많아 꺼 두고, 켜면 더한다.
public enum BookletSource: String, Codable, Sendable, CaseIterable {
    case assignment
    case pastExam = "past_exam"
    // 정리 노트로 옮긴 렉처의 정리와, 렉처 쪽을 읽고 Claude가 쓴 문제다.
    case lecture
    case exercise
    case textbook

    public init(_ source: ProblemSource) {
        self =
            switch source {
            case .assignment: .assignment
            case .pastExam: .pastExam
            case .note, .claude: .lecture
            case .exercise: .exercise
            case .textbook: .textbook
            }
    }

    public var isDefault: Bool { self != .textbook }

    public static let defaults = allCases.filter(\.isDefault)

    // 문제가 없어도 목록에 보이는 재료다. 사용자가 말한 재료에 문제가 없다는 것도 알아야 하기 때문이다.
    public var isAlwaysListed: Bool { self == .assignment || self == .pastExam || self == .lecture }
}
