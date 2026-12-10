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

extension Course {
    // 강의 코드마다의 짧은 이름이다(`EC4207`). 교차 개설 과목은 코드마다 하나씩이다.
    public func codeTags(in catalog: Catalog) -> [String] {
        let head = number.split(separator: "-").first.map(String.init) ?? ""
        return codes.compactMap { id in catalog.code(id).map { $0.prefix + head } }
    }
}

extension RetakePlan {
    // 새로 만드는 과목 `course`가 이어질 처음 과목이다. 재수강하기로 한 학기에 그 코드(대체 과목을 적었으면 그 코드, 아니면
    // 처음 과목의 코드)로 만든 과목이면 처음 과목에 저절로 이어서, 몇 해 뒤에 연결을 기억해 손으로 잇지 않아도 된다.
    public static func original(for course: Course, in semester: Semester, among courses: [Course], catalog: Catalog) -> Course? {
        let tags = Set(course.codeTags(in: catalog).map { $0.uppercased() })
        guard !tags.isEmpty else { return nil }
        return courses.first { original in
            guard let plan = original.retake, plan.year == semester.year, plan.term == semester.term, original.id != course.id,
                !courses.contains(where: { $0.retakeOf == original.id })
            else { return false }
            let wanted = plan.code.map { [$0.uppercased()] } ?? original.codeTags(in: catalog).map { $0.uppercased() }
            return !tags.isDisjoint(with: wanted)
        }
    }
}
