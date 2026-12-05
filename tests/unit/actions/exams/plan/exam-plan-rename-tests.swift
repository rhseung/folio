import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Testing

struct ExamPlanRenameTests {
    let plan: ExamPlanActionTests
    var course: UUID { ExamPlanActionTests.course }
    let now = ExamPlanActionTests.at(12, 1)

    init() throws {
        plan = try ExamPlanActionTests()
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, start: day(12, 1), end: day(12, 4)), at: now)
    }

    func day(_ month: Int, _ d: Int) -> LocalDate { ExamPlanActionTests.day(month, d) }
    func solve(_ note: UUID) throws -> ExamPlanItem { try plan.item(.note(note, .solve)) }

    func rows() throws -> [PlanRow] {
        let log = try ActionContext(gist: plan.gist, device: plan.device).store(course).log.readAll().studyLog
        let study = CourseStudy(
            file: try plan.file(), cards: [], log: log, settings: Settings(), calendar: ExamPlanActionTests.calendar, now: now)
        return study.planRows(of: try plan.planned())
    }

    func rename(_ items: [UUID], _ title: String) throws {
        try plan.run(ExamPlanRename(course: course, exam: plan.exam, items: items, title: title), at: now)
    }

    @Test func stepsNamedAlikeOnOneDayAreOneRowWithAStepPerNote() throws {
        let items = [try solve(plan.brooks).id, try solve(plan.hall).id]
        try plan.run(ExamPlanMove(course: course, exam: plan.exam, items: items, day: day(12, 3)), at: now)
        try rename(items, "  퀴즈 대비 문제풀이 ")

        let row = try #require(try rows().first { $0.title == "퀴즈 대비 문제풀이" })
        // 단계는 정리 노트의 차례이고, 노트를 번호로 부른다.
        #expect(row.day == day(12, 3) && row.spansNotes && row.topic == "01, 02")
        #expect(row.steps.map(\.note) == [plan.hall, plan.brooks] && row.steps.map(\.name) == ["01", "02"])
        // 단계마다 제 노트의 문제집을 열고, 줄의 이름은 어느 노트도 열지 않는다.
        #expect(row.steps.map { row.link(for: $0) } == [.booklet(plan.hall, .solve), .booklet(plan.brooks, .solve)])
        #expect(row.link(for: nil) == nil && row.companion(for: nil) == nil)
        #expect(row.commands(today: day(12, 1)).contains(.rename))

        // 이름을 붙인 항목은 다시 놓아도 그 날에 남는다.
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, end: day(12, 8)), at: now)
        #expect(try solve(plan.hall).day == day(12, 3) && solve(plan.hall).rowTitle == "퀴즈 대비 문제풀이")
    }

    @Test func aNamedRowOfOneNoteKeepsItsTopic() throws {
        try rename([try solve(plan.hall).id], "Hall 문제 다시")
        let row = try #require(try rows().first { $0.title == "Hall 문제 다시" })
        #expect(row.topic == "Hall의 정리" && !row.spansNotes && row.link(for: nil) == .booklet(plan.hall, .solve))
        // 같은 노트의 이름 없는 단계는 따로 그 노트의 줄이다.
        #expect(try rows().contains { $0.title.hasPrefix("01 ") && $0.steps.allSatisfy { $0.stage != .solve } })
    }

    @Test func anEmptyNameSplitsTheRowBackIntoNotes() throws {
        let items = [try solve(plan.brooks).id, try solve(plan.hall).id]
        try plan.run(ExamPlanMove(course: course, exam: plan.exam, items: items, day: day(12, 3)), at: now)
        try rename(items, "묶음")
        try rename(items, " ")
        #expect(try solve(plan.hall).rowTitle == nil)
        #expect(try !rows().contains { $0.title == "묶음" })
        #expect(try rows().filter { $0.day == day(12, 3) }.allSatisfy { !$0.spansNotes })
    }

    @Test func onlyNoteStagesTakeAName() throws {
        try plan.run(ExamPlanAdd(course: course, exam: plan.exam, title: "교재 3장 다시 읽기", day: day(12, 2)), at: now)
        let task = try #require(try plan.planned().plan.first { $0.target.kind == .custom })
        #expect(throws: ActionError.self) { try rename([task.id], "읽기") }
    }
}
