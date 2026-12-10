import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "course expected-reset", "한 학기 과목들의 가정 성적을 모두 지우기. 확정 성적은 그대로다", done: "가정 성적을 지웠습니다",
    examples: ["folio course expected-reset", "folio course expected-reset 2026-3 --dry-run"], phrases: ["가정 성적 지우기", "시뮬레이션 초기화"])
public struct CourseExpectedReset {
    /// 학기. 빼면 지금 학기
    @Arg var semester: Semester.ID?

    public func run(_ ctx: ActionContext) throws {
        guard let semester = try semester ?? ctx.transcript().semesters.current(on: LocalDate(ctx.now, in: ctx.calendar))?.id else {
            throw ActionError.notFound(String(localized: .errorNotFoundSemester))
        }
        for course in try ctx.gist.allCourses() where course.semesterId == semester && course.expectedGrade != nil {
            try ctx.edit(course.id) { $0.course.expectedGrade = nil }
        }
    }
}
