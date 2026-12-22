import FolioDomain
import Foundation

public struct TranscriptRow: Encodable {
    public var semester: String
    public var code: String
    public var courseId: UUID
    public var title: String
    public var credits: Double
    public var gradingMode: GradingMode
    public var grade: String?
    // 성적이 나오기 전에 넣어 둔 가정 성적
    public var expectedGrade: String?
    // 재수강으로 다른 학기의 성적이 대신 들어 평점에 들지 않는 과목
    public var replaced: Bool
    // 재수강 예정 학기. 2029-3이나 2029-3:MM4402
    public var retake: String?

    static func rows(_ ctx: ReadContext, in semesters: [Semester]) throws -> [TranscriptRow] {
        let catalog = try ctx.catalog()
        let courses = try ctx.courses()
        let standings = RetakeStanding.standings(of: courses.map(\.file.course), catalog: catalog)
        return semesters.flatMap { s in
            courses.filter { $0.file.course.semesterId == s.id }.sorted { $0.code < $1.code }.map { c in
                let course = c.file.course
                return TranscriptRow(
                    semester: GPAShow.name(of: s), code: c.code, courseId: c.id, title: course.title, credits: course.credits,
                    gradingMode: course.gradingMode, grade: catalog.grade(course.finalGrade)?.symbol,
                    expectedGrade: course.finalGrade == nil ? catalog.grade(course.expectedGrade)?.symbol : nil,
                    replaced: standings[course.id] != nil,
                    retake: course.retake.flatMap { plan in plan.folder.map { $0.name + (plan.code.map { ":" + $0 } ?? "") } })
            }
        }
    }
}
