import Foundation

// 과목 하나의 성적을 평어마다 바꿔 넣었을 때의 학기 평점과 누적 평점이다. 다른 과목은 확정 성적과 가정 성적 그대로 둔다.
public struct GradeWhatIf: Sendable, Equatable, Identifiable {
    public var grade: LetterGrade
    public var semester: GPACalculator.Summary
    public var cumulative: GPACalculator.Summary
    public var percentile: Double?
    // 그 학기에 조건을 채우지 못하는 장학금이다.
    public var failing: [Scholarship]
    // 이 성적이면 재수강할 수 있는지다.
    public var canRetake: Bool
    public var id: UUID { grade.id }

    public static func rows(course id: UUID, courses: [Course], transcript: Transcript, catalog: Catalog) -> [GradeWhatIf] {
        guard let course = courses.first(where: { $0.id == id }),
            let semester = transcript.semesters.first(where: { $0.id == course.semesterId })
        else { return [] }
        // 재수강 과목은 받을 수 없는 상한 위의 평어를 넣어 보지 않는다.
        return catalog.grades(for: course, retake: transcript.retake).map { grade in
            var tried = courses
            for i in tried.indices where tried[i].id == id {
                tried[i].finalGrade = grade.id
            }
            let settled = GPACalculator.settled(tried, catalog: catalog, expected: true)
            let summary = GPACalculator.semester(semester, courses: settled, catalog: catalog)
            return GradeWhatIf(
                grade: grade, semester: summary,
                cumulative: GPACalculator.cumulative(semesters: transcript.semesters, courses: settled, catalog: catalog),
                percentile: summary.gpa.map(transcript.percentile.percentile),
                failing: semester.isRegular
                    ? transcript.scholarships.filter { !$0.shortfalls(summary, percentile: transcript.percentile).isEmpty } : [],
                canRetake: transcript.retake.canRetake(grade))
        }
    }
}
