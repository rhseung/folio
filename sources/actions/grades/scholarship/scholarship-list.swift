import FolioDomain
import Foundation

@Query(
    "scholarship list", "장학금마다 정규학기의 기준 충족 여부와 미달 횟수",
    discussion: "성적이 다 나오지 않은 학기는 가정 성적(folio course set --expected-grade)을 넣어 심사하고 예상으로 표시한다.",
    examples: ["folio scholarship list", "folio scholarship list --json"], phrases: ["장학금 유지", "장학금 탈락", "계속지원 심사"], grades: true)
public struct ScholarshipList {
    public struct Term: Encodable {
        public var semester: String
        public var credits: Double
        public var gpa: Double?
        public var percentile: Double?
        public var passes: Bool
        // 채우지 못한 조건. grade(평점과 백분위), credits(이수학점)
        public var shortfalls: [String]
        public var expected: Bool
    }

    public struct Row: Encodable {
        public var name: String
        public var minGPA: Double?
        public var minPercentile: Double?
        public var minCredits: Double
        public var maxFailures: Int?
        public var failures: Int
        public var expectedFailures: Int
        public var lost: Bool
        public var terms: [Term]
    }

    public func read(_ ctx: ReadContext) throws -> [Row] {
        let transcript = try ctx.transcript()
        return ScholarshipStanding.standings(
            transcript.scholarships, semesters: transcript.semesters, courses: try ctx.allCourses(), catalog: try ctx.catalog(),
            percentile: transcript.percentile
        )
        .map { standing in
            let s = standing.scholarship
            return Row(
                name: s.name, minGPA: s.minGPA, minPercentile: s.minPercentile, minCredits: s.minCredits, maxFailures: s.maxFailures,
                failures: standing.failures, expectedFailures: standing.expectedFailures, lost: standing.isLost,
                terms: standing.terms.map { term in
                    Term(
                        semester: GPAShow.name(of: term.semester), credits: term.summary.totalCredits, gpa: term.summary.gpa,
                        percentile: term.percentile, passes: term.passes,
                        shortfalls: term.shortfalls.map { $0 == .grade ? "grade" : "credits" }, expected: term.expected)
                })
        }
    }
}
