import Foundation

// 포기한 과목을 다시 들을 계획이다. 과목에 적어 두고, 그 학기가 오면 수강신청할 일로 보인다.
public struct RetakePlan: Codable, Sendable, Equatable, Hashable {
    public var year: Int
    public var term: Term
    // 같은 과목이 열리지 않을 때 대신 듣는 과목의 코드다(EC4207 대신 MM4402). 같은 과목이면 nil이다.
    public var code: String?

    public init(year: Int, term: Term, code: String? = nil) {
        self.year = year
        self.term = term
        self.code = code
    }

    public var folder: SemesterFolder? { SemesterFolder(year: year, term: term) }

    // CLI가 받는 꼴이다. `2029-3`이나 `2029-3:MM4402`.
    public init?(_ text: String) {
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        guard let first = parts.first, let folder = SemesterFolder(name: first) else { return nil }
        let code = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        self.init(year: folder.year, term: folder.term, code: code.isEmpty ? nil : code)
    }
}
