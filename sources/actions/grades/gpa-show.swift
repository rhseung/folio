import FolioDomain
import Foundation

@Query(
    "gpa", "학기별 학점과 GPA, 백분위, 누적과 전공",
    discussion: "재수강으로 다른 학기의 성적이 대신 드는 과목은 세지 않는다. 가정 성적(folio course set --expected-grade)을 넣은 과목이 있으면 그것까지 넣은 예상 GPA를 따로 적는다.",
    examples: ["folio gpa", "folio gpa --json"], phrases: ["평점", "학점 평균", "누적 학점"],
    grades: true)
public struct GPAShow {
    public struct Row: Encodable {
        public var name: String
        public var totalCredits: Double
        public var effectiveCredits: Double
        public var gpa: Double?
        // 학기 평점의 백분위. 누적과 전공에는 없다
        public var percentile: Double?
        // 가정 성적까지 넣은 GPA. 확정 GPA와 같으면 없다
        public var expectedGpa: Double?
    }

    // 학기마다 한 줄, 그 뒤에 누적과 전공 두 줄이다.
    public func read(_ ctx: ReadContext) throws -> [Row] {
        let catalog = try ctx.catalog()
        let all = try ctx.allCourses()
        let courses = GPACalculator.settled(all, catalog: catalog)
        let expected = GPACalculator.settled(all, catalog: catalog, expected: true)
        let semesters = try ctx.semesters()
        let rule = try ctx.transcript().percentile
        let row = { (name: String, s: GPACalculator.Summary, e: GPACalculator.Summary, percentile: Bool) in
            Row(
                name: name, totalCredits: s.totalCredits, effectiveCredits: s.effectiveCredits, gpa: s.gpa,
                percentile: percentile ? (s.gpa ?? e.gpa).map(rule.percentile) : nil, expectedGpa: e.gpa == s.gpa ? nil : e.gpa)
        }
        return semesters.map { s in
            row(
                Self.name(of: s), GPACalculator.semester(s, courses: courses, catalog: catalog),
                GPACalculator.semester(s, courses: expected, catalog: catalog), s.term != .credited && !s.isLeave)
        } + [
            row(
                String(localized: .gpaCumulative), GPACalculator.cumulative(semesters: semesters, courses: courses, catalog: catalog),
                GPACalculator.cumulative(semesters: semesters, courses: expected, catalog: catalog), false),
            row(
                String(localized: .gpaMajor), GPACalculator.major(courses: courses, catalog: catalog),
                GPACalculator.major(courses: expected, catalog: catalog), false),
        ]
    }

    public static func name(of s: Semester) -> String { s.folder?.name ?? s.source ?? String(localized: .semesterRecognized) }
}
