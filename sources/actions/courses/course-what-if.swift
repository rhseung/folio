import FolioDomain
import Foundation

@Query(
    "course what-if", "과목 하나의 성적을 평어마다 넣었을 때의 학기 평점, 누적 평점, 백분위, 장학금 기준, 재수강 가능 여부",
    discussion: "다른 과목은 확정 성적과 가정 성적 그대로 둔다. 아무것도 바꾸지 않는다.",
    examples: ["folio course what-if EC4207", "folio course what-if EC4207 --json"],
    phrases: ["성적 시뮬레이션", "F 받으면", "평점 어떻게", "성적별 평점", "재수강 가능"], grades: true)
public struct CourseWhatIf {
    @Arg public var course: Course.ID

    public struct Row: Encodable {
        public var grade: String
        public var semesterGpa: Double?
        public var cumulativeGpa: Double?
        public var percentile: Double?
        // 그 학기에 기준을 채우지 못하는 장학금
        public var failing: [String]
        public var canRetake: Bool
    }

    public func read(_ ctx: ReadContext) throws -> [Row] {
        GradeWhatIf.rows(course: course, courses: try ctx.allCourses(), transcript: try ctx.transcript(), catalog: try ctx.catalog())
            .map { row in
                Row(
                    grade: row.grade.symbol, semesterGpa: row.semester.gpa, cumulativeGpa: row.cumulative.gpa, percentile: row.percentile,
                    failing: row.failing.map(\.name), canRetake: row.canRetake)
            }
    }
}
