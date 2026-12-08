import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Testing

// 12/1부터 12/4까지 놓은 계획이다. Hall의 정리(정독, 증명, 문제풀이)가 12/1, 채색수(정독, 문제풀이)가 12/3이다.
struct ExamPlanOrderTests {
    let plan: ExamPlanActionTests
    var course: UUID { ExamPlanActionTests.course }
    let now = ExamPlanActionTests.at(12, 1)

    init() throws {
        plan = try ExamPlanActionTests()
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, start: day(12, 1), end: day(12, 4)), at: now)
    }

    func day(_ month: Int, _ d: Int) -> LocalDate { ExamPlanActionTests.day(month, d) }
    func stage(_ note: UUID, _ stage: PlanStage) throws -> ExamPlanItem { try plan.item(.note(note, stage)) }

    func rows(on now: Date? = nil) throws -> [PlanRow] {
        let log = try ActionContext(gist: plan.gist, device: plan.device).store(course).log.readAll().studyLog
        let study = CourseStudy(
            file: try plan.file(), cards: [], log: log, settings: Settings(), calendar: ExamPlanActionTests.calendar, now: now ?? self.now)
        return study.planRows(of: try plan.planned())
    }

    func titles(_ d: LocalDate) throws -> [String] { try rows().filter { $0.day == d }.map(\.title) }

    func order(_ items: [UUID], after: UUID? = nil, before: UUID? = nil, position: Double? = nil, day: LocalDate? = nil) throws {
        try plan.run(
            ExamPlanOrder(course: course, exam: plan.exam, items: items, after: after, before: before, position: position, day: day),
            at: now)
    }

    @Test func untouchedPlansKeepTheOldOrder() throws {
        #expect(try plan.planned().plan.allSatisfy { $0.order == nil })
        #expect(try titles(day(12, 1)) == ["정리 노트 만들기", "01 정독, 증명 및 문제풀이"])
    }

    @Test func detachingAStageMakesItsOwnRowRightAfter() throws {
        let solve = try stage(plan.hall, .solve)
        try plan.run(ExamPlanDetach(course: course, exam: plan.exam, items: [solve.id]), at: now)
        #expect(try titles(day(12, 1)) == ["정리 노트 만들기", "01 정독 및 증명", "01 문제풀이"])
        // 뗀 줄은 다시 합칠 수 있고, 단계가 둘인 줄은 더 뗄 수 있다.
        let split = try rows().filter { $0.day == day(12, 1) }
        #expect(split[2].apart.count == 2 && split[2].commands(today: day(12, 1)).contains(.merge))
        #expect(split[1].commands(today: day(12, 1)).contains(.detach) && !split[2].commands(today: day(12, 1)).contains(.detach))
        // 두 줄은 서로 다른 줄이라 id도 다르다.
        #expect(try Set(rows().map(\.id)).count == rows().count)
        // 뗀 단계만 자리를 받고, 다시 놓아도 그 자리에 남는다.
        #expect(try stage(plan.hall, .read).order == nil && stage(plan.hall, .solve).order != nil)
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, end: day(12, 8)), at: now)
        #expect(try stage(plan.hall, .solve).day == day(12, 1))
    }

    @Test func mergingBringsStagesBackToTheFirstOnesDayAndPlace() throws {
        let solve = try stage(plan.hall, .solve), read = try stage(plan.hall, .read)
        try plan.run(ExamPlanMove(course: course, exam: plan.exam, items: [solve.id], day: day(12, 3)), at: now)
        try plan.run(ExamPlanDetach(course: course, exam: plan.exam, items: [try stage(plan.hall, .proof).id]), at: now)
        #expect(try titles(day(12, 1)) == ["정리 노트 만들기", "01 정독", "01 증명"])

        try plan.run(
            ExamPlanMerge(course: course, exam: plan.exam, items: [read.id, try stage(plan.hall, .proof).id, solve.id]), at: now)
        #expect(try titles(day(12, 1)) == ["정리 노트 만들기", "01 정독, 증명 및 문제풀이"])
        #expect(try stage(plan.hall, .solve).day == day(12, 1))
    }

    @Test func mergingTakesStagesOfOneNoteOnly() throws {
        let items = [try stage(plan.hall, .solve).id, try stage(plan.brooks, .solve).id]
        #expect(throws: ActionError.self) { try plan.run(ExamPlanMerge(course: course, exam: plan.exam, items: items), at: now) }
        #expect(throws: ActionError.self) {
            try plan.run(ExamPlanMerge(course: course, exam: plan.exam, items: [items[0]]), at: now)
        }
    }

    @Test func orderingAfterAnItemOnAnotherDayMovesThereAndStandsRightAfterIt() throws {
        let hall = try stage(plan.hall, .solve), brooksRead = try stage(plan.brooks, .read), brooksSolve = try stage(plan.brooks, .solve)
        try plan.run(ExamPlanDetach(course: course, exam: plan.exam, items: [brooksSolve.id]), at: now)
        #expect(try titles(day(12, 3)) == ["02 정독", "02 문제풀이"])

        try order([hall.id], after: brooksRead.id)
        #expect(try titles(day(12, 3)) == ["02 정독", "01 문제풀이", "02 문제풀이"])
        #expect(try stage(plan.hall, .solve).day == day(12, 3))

        // 같은 자리의 뒤에 거듭 놓아도 서로 겹치지 않는다.
        try order([try stage(plan.hall, .proof).id], after: brooksRead.id)
        #expect(try titles(day(12, 3)) == ["02 정독", "01 증명", "01 문제풀이", "02 문제풀이"])

        try order([brooksSolve.id], before: brooksRead.id)
        #expect(try titles(day(12, 3)) == ["02 문제풀이", "02 정독", "01 증명", "01 문제풀이"])
    }

    @Test func aPositionFromTheScreenIsStoredAsGiven() throws {
        let solve = try stage(plan.brooks, .solve)
        try order([solve.id], position: 12.5, day: day(12, 2))
        let moved = try stage(plan.brooks, .solve)
        #expect(moved.order == 12.5 && moved.day == day(12, 2) && moved.isEdited)
    }

    @Test func aLateItemReorderedWithinTodayStaysLate() throws {
        let later = ExamPlanActionTests.at(12, 3)
        let read = try stage(plan.hall, .read)
        try plan.run(
            ExamPlanOrder(course: course, exam: plan.exam, items: [read.id], after: try stage(plan.brooks, .read).id), at: later)
        // 12/1의 항목은 12/3에 오늘로 얹혀 보인다. 오늘 안에서 자리만 바꾸면 날은 그대로라 밀린 줄로 남는다.
        #expect(try stage(plan.hall, .read).day == day(12, 1))
        let row = try #require(try rows(on: later).first { $0.steps.contains { $0.item == read.id } })
        #expect(row.day == day(12, 3) && row.lateFrom == day(12, 1))
    }

    @Test func aStagePlacedAgainIsCheckedByHandAndSaysSo() throws {
        let first = try stage(plan.hall, .proof)
        try plan.run(ExamPlanCheck(course: course, items: [first.id]), at: now)
        let again = UUID()
        try plan.run(ExamPlanPlace(id: again, course: course, exam: plan.exam, note: plan.hall, stage: .proof, day: day(12, 3)), at: now)

        let row = try #require(try rows().first { $0.steps.contains { $0.item == again } })
        // 처음 놓은 증명을 끝냈어도 다시 놓은 증명은 남아 있고, 이름이 "다시"를 말한다.
        #expect(row.day == day(12, 3) && row.title == "01 증명 다시" && !row.isDone)
        #expect(row.steps.map(\.again) == [true] && row.steps[0].progress == PlanProgress(done: 0, total: 1))
        // 처음 놓은 항목은 다시가 아니다.
        #expect(try rows().first { $0.steps.contains { $0.item == first.id } }?.steps.allSatisfy { !$0.again } == true)

        try plan.run(ExamPlanCheck(course: course, items: [again]), at: now)
        #expect(try rows().first { $0.steps.contains { $0.item == again } }?.isDone == true)
        // 처음 놓은 증명보다 앞 날에 한 번 더 놓고 계획을 다시 놓아 날짜순으로 줄을 세워도, 다시 놓은 쪽이 바뀌지 않는다.
        let early = UUID()
        try plan.run(ExamPlanMove(course: course, exam: plan.exam, items: [first.id], day: day(12, 4)), at: now)
        try plan.run(ExamPlanPlace(id: early, course: course, exam: plan.exam, note: plan.hall, stage: .proof, day: day(12, 2)), at: now)
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, end: day(12, 9)), at: now)
        #expect(try plan.planned().plan.filter { $0.target == .note(plan.hall, .proof) }.map(\.id).first == early)
        #expect(try Set(plan.planned().plan.filter { $0.again == true }.map(\.id)) == [again, early])
        #expect(try rows().flatMap(\.steps).first { $0.item == first.id }?.again == false)
        // 정리류 블록이 없는 노트에는 증명을 놓지 못한다.
        #expect(throws: ActionError.self) {
            try plan.run(ExamPlanPlace(course: course, exam: plan.exam, note: plan.brooks, stage: .proof, day: day(12, 3)), at: now)
        }

        // 다시 놓아도 손으로 놓은 항목은 남는다.
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, end: day(12, 8)), at: now)
        #expect(try plan.planned().plan.contains { $0.id == again && $0.day == day(12, 3) })

        // 다른 과목의 노트나 시험 날은 받지 않는다.
        #expect(throws: ActionError.self) {
            try plan.run(ExamPlanPlace(course: course, exam: plan.exam, note: UUID(), stage: .read, day: day(12, 3)), at: now)
        }
        #expect(throws: ActionError.self) {
            try plan.run(ExamPlanPlace(course: course, exam: plan.exam, note: plan.hall, stage: .read, day: day(12, 14)), at: now)
        }
    }

    @Test func orderingNeedsExactlyOnePlaceAndAnAllowedDay() throws {
        let solve = try stage(plan.hall, .solve), read = try stage(plan.brooks, .read)
        #expect(throws: ActionError.self) { try order([solve.id]) }
        #expect(throws: ActionError.self) { try order([solve.id], after: read.id, before: read.id) }
        #expect(throws: ActionError.self) { try order([solve.id], after: solve.id) }
        // 시험 날과 그 뒤로는 옮기지 못한다.
        #expect(throws: ActionError.self) { try order([solve.id], position: 1, day: day(12, 14)) }
        #expect(try stage(plan.hall, .solve).order == nil)
    }
}
