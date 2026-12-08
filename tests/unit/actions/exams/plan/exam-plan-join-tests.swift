import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Testing

struct ExamPlanJoinTests {
    let plan: ExamPlanActionTests
    let set = UUID()
    let first = Problem(number: "1", text: "Find a matching.")
    let second = Problem(number: "2", text: "Color the graph.")
    var course: UUID { ExamPlanActionTests.course }
    let now = ExamPlanActionTests.at(12, 1)

    init() throws {
        plan = try ExamPlanActionTests()
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, start: day(12, 1), end: day(12, 4)), at: now)
        var (a, b) = (first, second)
        a.unitIds = [plan.matching, plan.coloring]
        b.unitIds = [plan.coloring]
        try plan.run(ProblemSetAdd(id: set, course: course, title: "HW06", source: .assignment, problems: [a, b]), at: now)
    }

    func day(_ month: Int, _ d: Int) -> LocalDate { ExamPlanActionTests.day(month, d) }
    func solve(_ note: UUID) throws -> ExamPlanItem { try plan.item(.note(note, .solve)) }

    func join() throws {
        // 준 차례와 상관없이 정리 노트의 차례가 묶음의 차례다.
        let items = [try solve(plan.brooks).id, try solve(plan.hall).id]
        try plan.run(ExamPlanJoin(course: course, exam: plan.exam, items: items), at: now)
    }

    func study() throws -> CourseStudy {
        let log = try ActionContext(gist: plan.gist, device: plan.device).store(course).log.readAll().studyLog
        return CourseStudy(
            file: try plan.file(), cards: [], log: log, settings: Settings(), calendar: ExamPlanActionTests.calendar, now: now)
    }

    // PDF를 빌드하지 않고 만든 문제집의 기록만 쓴다.
    func make(_ note: UUID, _ problems: [UUID]) throws {
        let ctx = ActionContext(gist: plan.gist, device: plan.device, now: now, calendar: ExamPlanActionTests.calendar)
        try ctx.edit(course) { f in
            var b = f.booklet(note: note, kind: .solve) ?? Booklet(device: plan.device, at: now, noteId: note, kind: .solve)
            b.problems = problems
            f.booklets.removeAll { $0.id == b.id }
            f.booklets.append(b)
        }
    }

    func grade(_ problem: Problem, for note: UUID) throws {
        try plan.run(
            ProblemSolve(course: course, set: set, problem: problem.id, verdict: .correct, mode: .handwriting, booklet: note), at: now)
    }

    @Test func joinedStepsAreOneRowOnTheLatestDay() throws {
        let late = max(try solve(plan.hall).day, try solve(plan.brooks).day)
        #expect(try solve(plan.hall).day < late)
        try join()
        #expect(try solve(plan.hall).day == late && solve(plan.brooks).day == late)
        #expect(try solve(plan.hall).isEdited)

        let rows = try study().planRows(of: try plan.planned())
        let row = try #require(rows.first { $0.kind == .joined(plan.hall) })
        #expect(row.title == "기말 01 Hall의 정리 외 1" && row.steps.count == 2 && row.shownSteps.count == 1)
        #expect(row.link(for: .solve) == .booklet(plan.hall, .solve))
        #expect(row.commands(today: day(12, 1)).suffix(6) == [.done(false), .moveUp, .moveDown, .join, .split, .remove])
        // 묶은 문제풀이는 노트의 줄로 합칠 단계가 아니다. 메뉴에 합치기가 서지 않고, 액션도 막는다.
        let notes = rows.filter { if case .note = $0.kind { true } else { false } }
        #expect(notes.allSatisfy { $0.apart.isEmpty && !$0.commands(today: day(12, 1)).contains(.merge) })
        let read = try #require(try plan.planned().plan.first { $0.target == .note(plan.hall, .read) })
        #expect(throws: ActionError.self) {
            try plan.run(ExamPlanMerge(course: course, exam: plan.exam, items: [read.id, try solve(plan.hall).id]), at: now)
        }
        #expect(try solve(plan.hall).day == late)
        // 정독은 노트마다의 줄에 남는다.
        #expect(rows.filter { if case .note = $0.kind { true } else { false } }.flatMap(\.steps).allSatisfy { $0.stage != .solve })
        // 다시 놓아도 묶은 날에 남는다.
        try plan.run(ExamPlanMake(course: course, exam: plan.exam, end: day(12, 8)), at: now)
        #expect(try solve(plan.hall).day == late && solve(plan.brooks).day == late)
    }

    @Test func gradingTheJoinedBookletFinishesEveryJoinedStep() throws {
        try join()
        let pick = BookletPick(note: plan.brooks, kind: .solve)
        // 두 노트에 걸친 문제는 한 번만 든다.
        #expect(try pick.picked(in: study()) == [first.id, second.id])
        #expect(try study().progress(of: solve(plan.hall)) == PlanProgress(done: 0, total: 1))

        try make(plan.brooks, [first.id, second.id])
        try grade(first, for: plan.brooks)
        #expect(try study().progress(of: solve(plan.hall)) == PlanProgress(done: 1, total: 2))
        try grade(second, for: plan.hall)
        #expect(try study().isDone(solve(plan.hall)) && study().isDone(solve(plan.brooks)))
    }

    @Test func eitherNoteOfAGroupOffersEveryNotesOwnProblems() throws {
        var own = Problem(number: "1", text: "Prove Brooks' theorem for this graph.")
        own.kind = .solve
        let ctx = ActionContext(gist: plan.gist, device: plan.device, now: now, calendar: ExamPlanActionTests.calendar)
        try ctx.edit(course) { f in
            var notes = ProblemSet(device: plan.device, at: now, title: "기말 02", source: .note, problems: [own])
            notes.noteId = plan.brooks
            f.problemSets.append(notes)
        }
        try join()
        let study = try study()
        for note in [plan.hall, plan.brooks] {
            #expect(BookletPick(note: note, kind: .solve).candidates(in: study).map(\.id).contains(own.id))
        }
    }

    @Test func gradesFromTheNotesOwnBookletCarryIntoTheJoinedOne() throws {
        try make(plan.brooks, [first.id])
        try grade(first, for: plan.brooks)
        try join()
        try make(plan.hall, [first.id, second.id])
        #expect(try study().progress(of: solve(plan.hall)) == PlanProgress(done: 1, total: 2))
    }

    @Test func splittingBringsBackEachNotesBooklet() throws {
        try make(plan.hall, [first.id])
        let before = try #require(try plan.file().booklet(note: plan.hall, kind: .solve))
        try join()
        #expect(try plan.file().booklet(note: plan.brooks, kind: .solve)?.isMade == false)
        try make(plan.hall, [first.id, second.id])
        try plan.run(ExamPlanSplit(course: course, exam: plan.exam, item: try solve(plan.brooks).id), at: now)
        let file = try plan.file()
        #expect(file.booklet(note: plan.hall, kind: .solve)?.problems == before.problems)
        #expect(file.booklet(note: plan.hall, kind: .solve)?.joined == nil && file.booklet(note: plan.brooks, kind: .solve) == nil)
        #expect(throws: ActionError.self) {
            try plan.run(ExamPlanSplit(course: course, exam: plan.exam, item: try solve(plan.brooks).id), at: now)
        }
    }

    @Test func onlyTwoOrMoreSolveStepsJoin() throws {
        #expect(throws: ActionError.self) {
            try plan.run(ExamPlanJoin(course: course, exam: plan.exam, items: [try solve(plan.hall).id]), at: now)
        }
        #expect(throws: ActionError.self) {
            let read = try plan.item(.note(plan.brooks, .read)).id
            try plan.run(ExamPlanJoin(course: course, exam: plan.exam, items: [try solve(plan.hall).id, read]), at: now)
        }
        #expect(try plan.file().booklets.isEmpty)
    }

    @Test func aNoteLeftInThePlanAfterItsUnitLeftTheScopeStillJoins() throws {
        try plan.run(ExamScope(course: course, exam: plan.exam, unit: plan.coloring, included: false), at: now)
        try join()
        #expect(try plan.file().bookletNotes(of: plan.brooks, kind: .solve) == [plan.hall, plan.brooks])
    }

    @Test func onlyARowWithAnOpenSolveStepOffersOthersToJoin() throws {
        try plan.run(ExamPlanAdd(course: course, exam: plan.exam, title: "기출 훑기", day: day(12, 3)), at: now)
        let (study, exam) = (try study(), try plan.planned())
        let rows = study.planRows(of: exam)
        let task = try #require(rows.first { $0.title == "기출 훑기" })
        let hall = try #require(rows.first { row in row.steps.contains { $0.stage == .solve } })
        #expect(study.joinable(task, in: exam).isEmpty)
        #expect(study.joinable(hall, in: exam).compactMap(\.target.id) == [plan.hall, plan.brooks])
    }

    @Test func gatheringMarksAnOverdueStepLate() throws {
        // 12/1의 문제풀이를 못 하고 12/2에 뒤 날의 문제풀이와 묶는다.
        let items = [try solve(plan.hall), try solve(plan.brooks)]
        try plan.run(ExamPlanJoin(course: course, exam: plan.exam, items: items.map(\.id)), at: ExamPlanActionTests.at(12, 2))
        #expect(try solve(plan.hall).postponedFrom == items[0].day && solve(plan.brooks).postponedFrom == nil)
    }
}
