import FolioActions
import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

// 재수강, 가정 성적, 장학금, 휴학 학기, 응시하지 않는 시험의 액션이다. 성적은 모두 지어낸 것이다.
struct GradeOutlookActionTests {
    static let graphTheory = ActionTests.graphTheory
    static let fall = UUID(uuidString: "5E4F1A00-0000-4000-8000-000000000003") ?? UUID()
    let device = UUID()
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let gist: GISTStore
    let grades: [String: UUID]
    let math: UUID

    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
        let (device, now) = (device, now)
        let setup = ActionContext(gist: gist, device: device, now: now)
        var catalog = try setup.catalog()
        let points: [(String, Double)] = [("A0", 4), ("B+", 3.5), ("B0", 3), ("C+", 2.5), ("C0", 2), ("F", 0)]
        let added = points.map {
            LetterGrade(device: device, at: now, symbol: $0.0, points: $0.1, countsInGpa: true, countsInCredits: $0.0 != "F")
        }
        catalog.letterGrades = added
        let code = CourseCode(device: device, at: now, prefix: "MM")
        catalog.codes.append(code)
        try CatalogSet(catalog: catalog).run(setup)
        grades = Dictionary(uniqueKeysWithValues: added.map { ($0.symbol, $0.id) })
        math = code.id
    }

    @discardableResult
    func run(_ action: some Action) throws -> ActionContext {
        let ctx = ActionContext(gist: gist, device: device, now: now)
        try action.run(ctx)
        return ctx
    }

    func read() -> ReadContext { ReadContext(ActionContext(gist: gist, device: device, now: now)) }
    func course(_ id: UUID) throws -> Course { try ActionContext(gist: gist, device: device).file(id).course }

    @Test func aPlannedRetakeLinksTheCourseMadeInThatTermAndCapsItsGrade() throws {
        try run(
            CourseSet(course: Self.graphTheory, [.finalGrade(grades["F"]), .retake(RetakePlan(year: 2029, term: .fall, code: "MM4402"))]))
        let later = try #require(try run(SemesterAdd(year: 2029, term: .fall)).made)
        // 대체 과목의 코드로 그 학기에 만든 과목은 처음 과목에 이어진다. 다른 코드의 과목은 이어지지 않는다.
        let again = try #require(try run(CourseAdd(code: math, number: "4402-01", title: "그래프 이론", semester: later)).made)
        let other = try #require(try run(CourseAdd(code: math, number: "2001-01", title: "선형대수", semester: later)).made)
        #expect(try course(again).retakeOf == Self.graphTheory && course(other).retakeOf == nil)

        // 재수강 성적은 B+를 넘지 못하고, 가정 성적도 같다. 거절되면 아무것도 쓰지 않는다.
        #expect(throws: ActionError.self) { try run(CourseSet(course: again, [.finalGrade(grades["A0"])])) }
        #expect(throws: ActionError.self) { try run(CourseSet(course: again, [.expectedGrade(grades["A0"])])) }
        #expect(try course(again).finalGrade == nil && course(again).expectedGrade == nil)
        try run(CourseSet(course: again, [.finalGrade(grades["B+"])]))

        // 성적표에서 처음 과목은 R로 밀려나고 재수강 예정이 남는다.
        let rows = try TranscriptList().read(read())
        let first = try #require(rows.first { $0.courseId == Self.graphTheory })
        #expect(first.replaced && first.grade == "F" && first.retake == "2029-3:MM4402")
        #expect(rows.first { $0.courseId == again }?.replaced == false)
    }

    // 예정을 적은 뒤에 처음 성적이 재수강할 수 없는 성적으로 나오면 그 학기에 만든 과목을 잇지 않는다.
    @Test func aPlannedRetakeIsNotLinkedOnceTheFirstGradeIsTooHigh() throws {
        try run(CourseSet(course: Self.graphTheory, [.retake(RetakePlan(year: 2029, term: .fall, code: "MM4402"))]))
        try run(CourseSet(course: Self.graphTheory, [.finalGrade(grades["B+"])]))
        let later = try #require(try run(SemesterAdd(year: 2029, term: .fall)).made)
        let again = try #require(try run(CourseAdd(code: math, number: "4402-01", title: "그래프 이론", semester: later)).made)
        #expect(try course(again).retakeOf == nil)
        try run(CourseSet(course: again, [.finalGrade(grades["A0"])]))
    }

    @Test func linkingARetakeNeedsAnEligibleFirstGrade() throws {
        let later = try #require(try run(SemesterAdd(year: 2029, term: .fall)).made)
        let again = try #require(try run(CourseAdd(code: math, number: "4402-01", title: "그래프 이론", semester: later)).made)
        // C+는 재수강할 수 있는 성적이 아니다.
        try run(CourseSet(course: Self.graphTheory, [.finalGrade(grades["C+"])]))
        #expect(throws: ActionError.self) { try run(CourseSet(course: again, [.retakeOf(Self.graphTheory)])) }
        try run(CourseSet(course: Self.graphTheory, [.finalGrade(grades["C0"])]))
        try run(CourseSet(course: again, [.retakeOf(Self.graphTheory)]))
        #expect(try course(again).retakeOf == Self.graphTheory)
        #expect(throws: ActionError.self) { try run(CourseSet(course: again, [.retakeOf(again)])) }
    }

    @Test func expectedGradesStayApartFromFinalGradesAndResetTogether() throws {
        try run(CourseSet(course: Self.graphTheory, [.expectedGrade(grades["F"])]))
        #expect(try course(Self.graphTheory).finalGrade == nil && course(Self.graphTheory).expectedGrade == grades["F"])
        let rows = try GPAShow().read(read())
        let fall = try #require(rows.first { $0.name == "2026-3" })
        // 확정 GPA는 없고 예상 GPA만 있다.
        #expect(fall.gpa == nil && fall.expectedGpa == 0)
        let whatIf = try CourseWhatIf(course: Self.graphTheory).read(read())
        #expect(whatIf.first { $0.grade == "B+" }?.semesterGpa == 3.5 && whatIf.first { $0.grade == "F" }?.canRetake == true)

        try run(CourseExpectedReset(semester: Self.fall))
        #expect(try course(Self.graphTheory).expectedGrade == nil)
    }

    @Test func scholarshipsAreAddedChangedJudgedAndRemoved() throws {
        try run(ScholarshipAdd(name: "이공계", minGPA: 3.5, minPercentile: 87, minCredits: 3, maxFailures: 2))
        #expect(throws: ActionError.self) { try run(ScholarshipAdd(name: "이공계")) }
        try run(CourseSet(course: Self.graphTheory, [.finalGrade(grades["F"])]))
        var rows = try ScholarshipList().read(read())
        var term = try #require(rows.first?.terms.first { $0.semester == "2026-3" })
        // 성적이 다 나오지 않은 학기라 확정 미달이 아니라 예상 미달로 센다.
        #expect(!term.passes && term.expected && rows.first?.failures == 0 && rows.first?.expectedFailures == 1)
        try run(CourseSet(course: Self.graphTheory, [.finalGrade(grades["A0"])]))
        try run(ScholarshipSet(name: "이공계", rename: .set("국가우수"), maxFailures: .set(nil)))
        rows = try ScholarshipList().read(read())
        term = try #require(rows.first?.terms.first { $0.semester == "2026-3" })
        #expect(rows.first?.name == "국가우수" && rows.first?.maxFailures == nil)
        try run(ScholarshipRemove(name: "국가우수"))
        #expect(try ScholarshipList().read(read()).isEmpty)
        #expect(throws: ActionError.self) { try run(ScholarshipRemove(name: "국가우수")) }
    }

    @Test func aLeaveTermHasNoFolderAndIsNotTheCurrentTerm() throws {
        let id = try #require(try run(SemesterAdd(year: 2027, term: .spring, leave: "군휴학")).made)
        let transcript = try ActionContext(gist: gist, device: device).transcript()
        #expect(transcript.semesters.first { $0.id == id }?.leave == "군휴학")
        #expect(!FileManager.default.fileExists(atPath: gist.url.appending(path: "2027-1").path))
        let today = LocalDate(now, in: .current)
        #expect(transcript.semesters.current(on: today)?.id != id)
        try run(SemesterSet(semester: id, leave: .set(nil)))
        #expect(try ActionContext(gist: gist, device: device).transcript().semesters.first { $0.id == id }?.isLeave == false)
    }

    @Test func aSkippedExamLeavesThePlanAndComesBack() throws {
        let far = now.addingTimeInterval(30 * 86_400)
        let made = try #require(try run(ExamAdd(course: Self.graphTheory, title: "기말고사", start: far)).made)
        try run(ExamPlanAdd(course: Self.graphTheory, exam: made, title: "교재 다시 읽기", day: LocalDate(now, in: .current)))
        let file = try ActionContext(gist: gist, device: device).file(Self.graphTheory)
        let exam = try #require(file.exams.first { $0.id == made })
        #expect(!exam.plan.isEmpty)
        try run(ExamSet(course: Self.graphTheory, exam: exam.id, skipped: .set(true)))
        var saved = try #require(try ActionContext(gist: gist, device: device).file(Self.graphTheory).exams.first { $0.id == exam.id })
        let today = LocalDate(now, in: .current)
        // 날짜가 먼 시험도 응시하지 않으면 지난 시험으로 본다. 계획 항목은 지우지 않는다.
        #expect(saved.isSkipped && saved.isOver(now: now, today: today, calendar: .current) && saved.plan == exam.plan)
        try run(ExamSet(course: Self.graphTheory, exam: exam.id, skipped: .set(false)))
        saved = try #require(try ActionContext(gist: gist, device: device).file(Self.graphTheory).exams.first { $0.id == exam.id })
        #expect(!saved.isSkipped && !saved.isOver(now: now, today: today, calendar: .current))
    }
}
