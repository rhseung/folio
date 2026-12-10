import Foundation

// 장학금 하나를 정규학기마다 심사한 결과다. 화면과 CLI가 이 값을 그리기만 한다.
public struct ScholarshipStanding: Sendable, Equatable, Identifiable {
    public struct Term: Sendable, Equatable, Identifiable {
        public var semester: Semester
        public var summary: GPACalculator.Summary
        public var percentile: Double?
        public var shortfalls: [Scholarship.Shortfall]
        // 성적이 다 나오지 않아 가정 성적으로 심사한 학기다.
        public var expected: Bool
        public var id: UUID { semester.id }
        public var passes: Bool { shortfalls.isEmpty }
    }

    public var scholarship: Scholarship
    public var terms: [Term]
    public var id: UUID { scholarship.id }

    // 확정 성적으로 미달한 횟수다.
    public var failures: Int { terms.count { !$0.expected && !$0.passes } }
    // 가정 성적까지 넣으면 미달할 횟수다.
    public var expectedFailures: Int { terms.count { !$0.passes } }
    public var isLost: Bool { scholarship.maxFailures.map { failures >= $0 } ?? false }
    public var wouldBeLost: Bool { scholarship.maxFailures.map { expectedFailures >= $0 } ?? false }

    // 휴학 중에는 지급이 유보되고 복학하는 학기에 휴학 직전 정규학기의 성적으로 심사한다. 그 학기다.
    public static func reviewed(before semester: Semester, in semesters: [Semester]) -> Semester? {
        semesters.filter { $0.isRegular && $0.order < semester.order }.max { $0.order < $1.order }
    }

    // 정규학기 가운데 성적이 하나라도 있는 학기를 심사한다. 성적이 없는 과목이 남은 학기는 가정 성적을 넣어 심사하고, 가정
    // 성적도 없어 평점이 나오지 않는 학기는 심사하지 않는다.
    public static func standings(
        _ scholarships: [Scholarship], semesters: [Semester], courses: [Course], catalog: Catalog, percentile rule: PercentileRule
    ) -> [ScholarshipStanding] {
        let order = Dictionary(semesters.map { ($0.id, $0.order) }, uniquingKeysWith: { a, _ in a })
        let regular = semesters.filter(\.isRegular).sorted { $0.order < $1.order }
        return scholarships.map { scholarship in
            let terms = regular.compactMap { semester -> Term? in
                let members = courses.filter { $0.semesterId == semester.id }
                guard !members.isEmpty else { return nil }
                let open = members.contains { $0.finalGrade == nil }
                // 심사는 그 학기 성적이 나온 때에 끝난다. 뒤 학기의 재수강이 지난 학기의 과목을 R로 바꿔 이미 통과한 학기를
                // 미달로 만들거나 지난 미달을 지우지 않도록, 그 학기까지의 과목만으로 센다.
                let upTo = courses.filter { c in c.semesterId.flatMap { order[$0] }.map { $0 <= semester.order } ?? false }
                let summary = GPACalculator.semester(
                    semester, courses: GPACalculator.settled(upTo, catalog: catalog, expected: open), catalog: catalog)
                guard summary.gpa != nil || !open else { return nil }
                return Term(
                    semester: semester, summary: summary, percentile: summary.gpa.map(rule.percentile),
                    shortfalls: scholarship.shortfalls(summary, percentile: rule), expected: open)
            }
            return ScholarshipStanding(scholarship: scholarship, terms: terms)
        }
    }
}
