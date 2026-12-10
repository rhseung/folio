import FolioCore
import Foundation

public struct Transcript: Codable, Sendable, Equatable {
    public var semesters: [Semester]
    public var unfiledCourses: [Course]
    public var targetGPA: Double?
    public var graduation: GraduationRule
    public var retake: RetakeRule
    public var percentile: PercentileRule
    public var scholarships: [Scholarship]

    // 목표를 정하지 않았을 때 계산에 쓰는 값이다.
    public static let defaultTargetGPA = 4.3

    public init(semesters: [Semester] = [], targetGPA: Double? = nil, graduation: GraduationRule = .init()) {
        self.semesters = semesters
        self.unfiledCourses = []
        self.targetGPA = targetGPA
        self.graduation = graduation
        self.retake = .init()
        self.percentile = .init()
        self.scholarships = []
    }

    enum CodingKeys: String, CodingKey { case semesters, unfiledCourses, targetGPA, graduation, retake, percentile, scholarships }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        semesters = try c.decodeIfPresent([Semester].self, forKey: .semesters) ?? []
        unfiledCourses = try c.decodeIfPresent([Course].self, forKey: .unfiledCourses) ?? []
        targetGPA = try c.decodeIfPresent(Double.self, forKey: .targetGPA)
        graduation = try c.decodeIfPresent(GraduationRule.self, forKey: .graduation) ?? .init()
        retake = try c.decodeIfPresent(RetakeRule.self, forKey: .retake) ?? .init()
        percentile = try c.decodeIfPresent(PercentileRule.self, forKey: .percentile) ?? .init()
        scholarships = try c.decodeIfPresent([Scholarship].self, forKey: .scholarships) ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(semesters, forKey: .semesters)
        if !unfiledCourses.isEmpty { try c.encode(unfiledCourses, forKey: .unfiledCourses) }
        try c.encodeIfPresent(targetGPA, forKey: .targetGPA)
        try c.encode(graduation, forKey: .graduation)
        // 기본값 그대로면 쓰지 않는다. 규정을 고친 적 없는 파일이 이 판을 처음 지날 때 바뀌지 않는다.
        if retake != .init() { try c.encode(retake, forKey: .retake) }
        if percentile != .init() { try c.encode(percentile, forKey: .percentile) }
        if !scholarships.isEmpty { try c.encode(scholarships, forKey: .scholarships) }
    }
}

extension [Semester] {
    // 날짜를 늦게 채우는 일이 많으므로, 시작일이 없는 학기는 시작한 것으로 본다. 인정학기는 날짜와 학기 폴더가
    // 없으므로 지금 학기가 되지 않는다.
    public func current(on today: LocalDate) -> Semester? {
        // 날짜를 적지 않은 휴학 학기는 시작한 것으로 보지 않는다. 몇 해 뒤까지 미리 적어 두는 학기라, 시작한 것으로 보면 가장
        // 먼 휴학 학기가 지금 학기가 된다.
        let terms = filter { $0.term != .credited && !($0.isLeave && $0.start == nil) }.sorted { $0.order < $1.order }
        return terms.last { ($0.start.map { $0 <= today } ?? false) && ($0.end.map { today <= $0 } ?? true) }
            ?? terms.last { ($0.start ?? today) <= today } ?? terms.first
    }
}
