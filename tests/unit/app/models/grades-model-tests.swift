import FolioActions
import FolioDomain
import Foundation
import Testing

@testable import Folio

// 저장소가 공개이므로 지어낸 성적만 쓴다.
@MainActor
struct GradesModelTests {
    let device = UUID()

    func grade(_ symbol: String, _ points: Double?) -> LetterGrade {
        LetterGrade(device: device, at: .now, symbol: symbol, points: points, countsInGpa: points != nil, countsInCredits: true)
    }

    func workspace() throws -> Workspace {
        let workspace = try fixtureWorkspace()
        var catalog = workspace.catalog
        catalog.letterGrades = [grade("A0", 4), grade("B0", 3), grade("F", 0)]
        workspace.saveCatalog(catalog)
        return workspace
    }

    @Test func choosingAnotherGoalDropsTheTypedRemainingCredits() throws {
        let model = GradesModel(workspace: try workspace())
        model.remaining = 30
        #expect(model.remainingCredits == 30)
        model.targetProgram = UUID()
        #expect(model.remainingCredits == nil)
        #expect(model.remainingDetail == "과정 요건까지, 수강 중 포함")
    }

    @Test func needAboveTheTopGradeIsUnreachable() throws {
        let model = GradesModel(workspace: try workspace())
        model.remaining = 10
        model.target = 3.5
        #expect(model.needText == "3.500")
        #expect(model.needDetail == nil)
        model.target = 4.2
        #expect(model.unreachable)
        #expect(model.needDetail == "만점 4보다 높아 닿을 수 없습니다")
    }

    @Test func semestersInProgressShowEnrolledCreditsNewestFirst() throws {
        let model = GradesModel(workspace: try workspace())
        let rows = model.semesterRows
        #expect(rows.map(\.semester.id) == model.semesters.reversed().map(\.id))
        #expect(rows.filter(\.inProgress).allSatisfy { $0.enrolled > 0 })
        #expect(rows.contains { $0.semester.id == creditedTerm && $0.enrolled == 3 && !$0.inProgress })
    }

    // 가정 성적은 과목에 저장되고 확정 성적과 따로 센다.
    @Test func anExpectedGradeIsStoredOnTheCourseAndKeptApartFromTheFinalGrade() throws {
        let model = GradesModel(workspace: try workspace())
        var course = try #require(model.currentMembers.first)
        let a = try #require(model.catalog.letterGrades.first { $0.symbol == "A0" })
        #expect(model.simulatedTermDetail == "성적을 고르면 계산합니다" && !model.hasPicks)
        model.setPick(a.id, for: course)
        course = try #require(model.currentMembers.first { $0.id == course.id })
        #expect(course.expectedGrade == a.id && course.finalGrade == nil && model.pick(course) == a.id && model.hasPicks)
        #expect(model.simulatedTerm?.gpa == 4)
        #expect(model.simulatedTermDetail == "유효 \(course.credits.formatted())학점")
        // 확정 평점은 그대로 비어 있고, 학기 줄은 예상 평점과 백분위(55 + 4 × 10)를 따로 적는다.
        let row = try #require(model.semesterRows.first { $0.semester.id == course.semesterId })
        #expect(row.summary.gpa == nil && row.expected == "예상 4.000" && row.percentile == "백분위 95.0")
        #expect(model.gradeText(course).text == "예상 A0" && !model.gradeText(course).known)

        model.resetPicks()
        course = try #require(model.currentMembers.first { $0.id == course.id })
        #expect(course.expectedGrade == nil && !model.hasPicks)
        // 성적이 나온 과목은 가정 성적을 받지 않는다.
        model.workspace.run(CourseSet(course: course.id, [.finalGrade(a.id)]))
        course = try #require(model.currentMembers.first { $0.id == course.id })
        model.setPick(nil, for: course)
        #expect(model.isConfirmed(course) && model.pick(course) == a.id && model.confirmedGrade(course) == "확정 A0")
    }

    // 재수강으로 이어진 과목은 처음 성적이 R로 보이고, 성적을 고르는 칸은 B+ 위를 내놓지 않는다.
    @Test func aRetakeShowsRAndCapsItsGradeOptions() throws {
        let workspace = try fixtureWorkspace()
        var catalog = workspace.catalog
        catalog.letterGrades = [grade("A0", 4), grade("B+", 3.5), grade("B0", 3), grade("F", 0)]
        catalog.letterGrades[3].countsInCredits = false
        let code = CourseCode(device: device, at: .now, prefix: "MM")
        catalog.codes.append(code)
        workspace.saveCatalog(catalog)
        let model = GradesModel(workspace: workspace)
        let symbol = { (s: String) in catalog.letterGrades.first { $0.symbol == s }?.id }
        let first = try #require(model.currentMembers.first)
        workspace.run(
            CourseSet(course: first.id, [.finalGrade(symbol("F")), .retake(RetakePlan(year: 2029, term: .fall, code: "MM4402"))]))
        let later = try #require(workspace.run(SemesterAdd(year: 2029, term: .fall))?.made)
        let again = try #require(workspace.run(CourseAdd(code: code.id, number: "4402-01", title: "다시", semester: later))?.made)
        var retake = try #require(model.listed.first { $0.id == again })
        #expect(retake.retakeOf == first.id)
        #expect(model.gradeOptions(retake).map(\.symbol) == ["B+", "B0", "F"])
        #expect(model.memberDetail(retake).hasSuffix("\(first.title)의 재수강"))

        workspace.run(CourseSet(course: again, [.finalGrade(symbol("B+"))]))
        retake = try #require(model.listed.first { $0.id == again })
        let original = try #require(model.listed.first { $0.id == first.id })
        #expect(model.gradeText(original).text == "R" && !model.countsInGpa(original) && model.countsInGpa(retake))
        #expect(model.memberDetail(original).contains("처음 성적 F"))

        let outlook = GradeOutlookModel(workspace: workspace)
        let line = try #require(outlook.retakes.first)
        #expect(line.title == first.title && line.afterDetail == "재수강 성적 B+" && line.warning == nil)
    }

    @Test func scholarshipsAndLeaveTermsShowOnTheOutlook() throws {
        let workspace = try workspace()
        let outlook = GradeOutlookModel(workspace: workspace)
        #expect(outlook.scholarships.isEmpty && outlook.agenda.isEmpty && outlook.leaves == nil)
        let sheet = ScholarshipSheetModel(workspace: workspace, scholarship: nil)
        #expect(sheet.disabled)
        sheet.name = "이공계"
        sheet.usesGPA = true
        sheet.limitsFailures = true
        #expect(!sheet.disabled && sheet.apply())
        let line = try #require(outlook.scholarships.first)
        #expect(line.rule == "평점 3.5 이상, 12학점 이상" && line.failures == "미달 0/2회")
        // 같은 이름은 다시 넣을 수 없다.
        let again = ScholarshipSheetModel(workspace: workspace, scholarship: nil)
        again.name = "이공계"
        #expect(again.disabled && again.note != nil)

        workspace.run(SemesterAdd(year: 2027, term: .spring, leave: "군휴학"))
        workspace.run(SemesterAdd(year: 2027, term: .fall, leave: "군휴학"))
        #expect(outlook.leaves == "휴학 2027 봄학기부터 2027 가을학기까지, 군휴학")
        // 휴학 뒤 첫 학기인 2028 봄에 장학금을 심사한다.
        #expect(outlook.agenda.map(\.title) == ["2028 봄학기"])
        #expect(outlook.agenda.first?.lines == ["장학금 심사: 이공계, 2026 가을 성적으로"])
        #expect(outlook.whatIf.isEmpty == outlook.whatIfOptions.isEmpty)
    }

    @Test func theTrendAxisStaysSmallAndForward() {
        #expect(GradesModel.axis(from: 2.5, to: 4.5).ticks == [2.5, 3, 3.5, 4, 4.5])
        #expect(GradesModel.axis(from: 0, to: 4.5).ticks.count == 10)
        let huge = GradesModel.axis(from: 0, to: 1e9)
        #expect(huge.ticks.count <= 11 && huge.domain == 0...1e9)
        let negative = GradesModel.axis(from: 0, to: -2)
        #expect(negative.domain == 0...0.5 && negative.ticks == [0, 0.5])
        #expect(GradesModel.axis(from: 0, to: .infinity).domain == 0...0.5)
    }

    @Test func trendPointsDashFromTheLastRecordedPoint() {
        let spring = Semester(device: device, at: .now, year: 2026, term: .spring)
        let fall = Semester(device: device, at: .now, year: 2026, term: .fall)
        let points = GradesModel.points([
            GPATrendPoint(semester: spring, gpa: 3.8, credits: 18, cumulative: 3.8),
            GPATrendPoint(semester: fall, gpa: 3, credits: 3, cumulative: 3.68),
        ])
        #expect(points.map(\.series) == [.semester, .cumulative, .semester, .cumulative])
        #expect(GradesModel.floor(points) == 2.5)
        #expect(GradesModel.legendValue(points, series: .semester, at: spring.shortTitle) == "3.800, 18학점")
        #expect(GradesModel.legendValue(points, series: .cumulative, at: nil) == "")

        var cumulative = points.filter { $0.series == .cumulative }
        #expect(GradesModel.dashed(cumulative).isEmpty)
        cumulative[1].simulated = true
        #expect(GradesModel.dashed(cumulative).map(\.gpa) == [3.8, 3.68])
        #expect(GradesModel.legendValue(cumulative, series: .cumulative, at: fall.shortTitle) == "3.680 예상")
    }
}

@MainActor
struct RequirementsModelTests {
    let device = UUID()

    @Test func balancePutsEachCardUnderTheShorterColumn() {
        #expect(RequirementsModel.balance([10, 3, 3, 2], by: { $0 }) == [[10], [3, 3, 2]])
        #expect(RequirementsModel.balance([4, 4], by: { $0 }) == [[4], [4]])
    }

    @Test func aCardLeadsWithItsLoneRootOrTheRootNamedLikeIt() {
        func row(_ name: String, depth: Int = 0) -> CategoryTreeRow {
            CategoryTreeRow(category: RequirementCategory(device: device, at: .now, name: name), depth: depth, group: "기초‧교양")
        }
        #expect(RequirementsModel.header(of: (group: "전공", rows: [row("전공학점"), row("전공필수", depth: 1)]))?.category.name == "전공학점")
        #expect(RequirementsModel.header(of: (group: "기초‧교양", rows: [row("기초과학"), row("기초‧교양")]))?.category.name == "기초‧교양")
        #expect(RequirementsModel.header(of: (group: "기타", rows: [row("가"), row("나")])) == nil)
        #expect(RequirementsModel.groupTitle("") == "기타")
    }

    @Test func noteSaysWhatTheFigureDoesNot() {
        let category = RequirementCategory(device: device, at: .now, name: "전공선택", minCredits: 18, maxCredits: 24)
        let status = { RequirementStatus(category: category, credits: $0) }
        #expect(RequirementLine.note(category, status(CategoryCredits(earned: 15, inProgress: 6))) == "수강 중 6, 3학점 남음")
        #expect(RequirementLine.note(category, status(CategoryCredits(earned: 27))) == "최대 24학점 초과")
        #expect(RequirementLine.note(category, status(CategoryCredits(earned: 20))) == "최대 24학점")
        let colloquium = RequirementCategory(device: device, at: .now, name: "콜로퀴움", minCount: 2)
        #expect(RequirementLine.note(colloquium, RequirementStatus(category: colloquium, credits: CategoryCredits(passed: 1))) == "1과목 남음")
    }

    @Test func subtitleFallsBackWithoutAProfileAndNamesAreListed() throws {
        let model = RequirementsModel(workspace: try fixtureWorkspace())
        #expect(model.subtitle == "학사편람에서 옮겨 적은 요건입니다. 항목을 누르면 고칩니다")
        #expect(model.names([]) == "없음")
    }

    @Test func removingACategoryLiftsItsChildren() throws {
        let workspace = try fixtureWorkspace()
        let parent = RequirementCategory(device: device, at: .now, name: "전공")
        let child = RequirementCategory(device: device, at: .now, name: "전공필수", parentId: parent.id)
        RequirementEditModel(workspace: workspace, category: parent).confirm()
        RequirementEditModel(workspace: workspace, category: child).confirm()
        #expect(workspace.catalog.categories.contains { $0.id == child.id && $0.parentId == parent.id })
        RequirementsModel.remove(parent, in: workspace)
        #expect(!workspace.catalog.categories.contains { $0.id == parent.id })
        #expect(workspace.catalog.categories.first { $0.id == child.id }?.parentId == nil)
    }

    @Test func applyingEverySuggestionAsksOnceThenAppliesThemAll() throws {
        let workspace = try fixtureWorkspace()
        var catalog = workspace.catalog
        let (ec, ma) = (CourseCode(device: device, at: .now, prefix: "EC"), CourseCode(device: device, at: .now, prefix: "MA"))
        let elective = RequirementCategory(device: device, at: .now, name: "전공선택")
        catalog.codes += [ec, ma]
        catalog.categories.append(elective)
        catalog.handbooks = [Handbook(year: 2026, source: "2026 학사편람", areas: ["EC4207": "전공선택", "MA2001": "전공선택"])]
        workspace.saveCatalog(catalog)
        let linear = UUID(uuidString: "C0000000-0000-4000-8000-000000000001")!
        #expect(workspace.run(CourseRename(course: graphTheory, title: .set("그래프 이론"), codes: .set([ec.id]), number: .set("4207"))) != nil)
        #expect(workspace.run(CourseRename(course: linear, title: .set("선형대수학"), codes: .set([ma.id]), number: .set("2001"))) != nil)

        let model = RequirementsModel(workspace: workspace)
        let suggestions = model.audit.suggestions
        #expect(suggestions.count == 2 && model.acceptRefusals(suggestions).all == nil)
        model.accept(suggestions)
        let pending = try #require(model.pending)
        #expect(pending.question.hasPrefix("과목 ") && pending.question.contains("그래프 이론") && pending.question.contains("선형대수학"))
        #expect(workspace.course(graphTheory)?.file.course.categoryIds.isEmpty == true)
        pending.perform()
        #expect(workspace.course(graphTheory)?.file.course.categoryIds == [elective.id])
        #expect(workspace.course(linear)?.file.course.categoryIds == [elective.id])
        #expect(model.audit.suggestions.isEmpty)
        let refused = model.acceptRefusals(suggestions)
        #expect(refused.all != nil && refused.rows.count == 2)
    }

    @Test func secondProgramStartsAsADoubleMajor() throws {
        let workspace = try fixtureWorkspace()
        var catalog = workspace.catalog
        catalog.codes = [CourseCode(device: device, at: .now, prefix: "EC"), CourseCode(device: device, at: .now, prefix: "MA")]
        workspace.saveCatalog(catalog)
        let model = ProfileModel(workspace: workspace)
        model.addProgram(catalog.codes[0].id)
        model.addProgram(catalog.codes[1].id)
        #expect(model.rule.programs.map(\.kind) == [.major, .doubleMajor])
        #expect(model.addableOptions.isEmpty)
        #expect(RequirementsModel(workspace: workspace).subtitle == "EC 주전공, MA 복수전공")
    }
}

@MainActor
struct CourseGradesModelTests {
    let device = UUID()

    func component(_ name: String, _ weight: Double, _ aggregation: Aggregation = .sum, expected: Int? = nil) -> GradeComponent {
        GradeComponent(device: device, at: .now, name: name, weight: weight, aggregation: aggregation, expectedCount: expected)
    }

    @Test func weightsNotAddingUpTo100AreFlagged() throws {
        let workspace = try fixtureWorkspace()
        let course = try #require(workspace.courses.first)
        let model = CourseGradesModel(workspace: workspace, course: course.id)
        var file = course.file
        file.components = [component("Quiz", 40), component("Final", 50)]
        #expect(model.componentsNote(file) == "비중 합계 90%, 100%가 아닙니다")
        file.components = [component("Quiz", 40), component("Final", 60)]
        #expect(model.componentsNote(file) == "비중 합계 100%")
    }

    @Test func componentDetailCountsOnlyScoresThatCount() throws {
        let workspace = try fixtureWorkspace()
        let course = try #require(workspace.courses.first)
        let model = CourseGradesModel(workspace: workspace, course: course.id)
        let quiz = component("Quiz", 20, .dropLowest(1), expected: 4)
        var file = course.file
        file.components = [quiz]
        file.scores = [
            ScoreEntry(device: device, at: .now, componentId: quiz.id, title: "1", score: 8, max: 10),
            ScoreEntry(device: device, at: .now, componentId: quiz.id, title: "2", score: 0, max: 10, excused: true),
        ]
        #expect(model.componentDetail(quiz, in: file) == "최저 1회 제외, 1/4회")
    }

    @Test func attendanceCapsSayWhatTheNextAbsenceCosts() throws {
        let workspace = try fixtureWorkspace()
        var catalog = workspace.catalog
        let b = LetterGrade(device: device, at: .now, symbol: "B0", points: 3, countsInGpa: true, countsInCredits: true)
        let f = LetterGrade(device: device, at: .now, symbol: "F", points: 0, countsInGpa: true, countsInCredits: false)
        catalog.letterGrades = [b, f]
        workspace.saveCatalog(catalog)

        let course = try #require(workspace.courses.first)
        let model = CourseGradesModel(workspace: workspace, course: course.id)
        var file = course.file
        file.attendance = []
        file.policy.attendanceCap = [AttendanceCap(absences: 9, maxGrade: f.id), AttendanceCap(absences: 6, maxGrade: b.id)]
        file.policy.latesPerAbsence = 3

        let a = model.attendance(file)
        #expect(a.absences == 0 && a.cap == nil)
        #expect(a.detail == "6회 B0, 9회 F, 지각 3회를 결석 1회로 셈")
        #expect(model.nextText(a) == "6회 더 결석하면 최대 B0")
        file.policy = GradePolicy()
        #expect(model.attendance(file).detail == "결석 상한 규칙이 없습니다")
    }

    @Test func aLateRuleThatRefusesLateWorkSaysSo() throws {
        let workspace = try fixtureWorkspace()
        let course = try #require(workspace.courses.first)
        let model = CourseGradesModel(workspace: workspace, course: course.id)
        var file = course.file
        file.policy.lateRule = LateRule(percentPerDay: 10, days: 3)
        #expect(model.lateRule(file) == "하루 10% 감점, 3일까지")
        file.policy.lateRule = LateRule(percentPerDay: 0, days: 0)
        #expect(model.lateRule(file) == "늦은 제출 불가")
        file.policy.lateRule = LateRule(percentPerDay: 100)
        #expect(model.lateRule(file) == "늦은 제출 불가")
    }

    // 받는 기간을 0으로 두면 감점 칸을 비워도 늦은 제출을 받지 않는 규칙이다. 감점 없이 다른 날수만 쓰면 여전히 틀렸다.
    @Test func zeroAcceptedDaysAloneRefusesLateWork() {
        var draft = LateRuleDraft(nil)
        draft.days = "0"
        #expect(!draft.invalid)
        #expect(draft.rule == LateRule(percentPerDay: 0, days: 0))
        draft.days = "3"
        #expect(draft.invalid)
        #expect(LateRuleDraft(LateRule(percentPerDay: 0, days: 0)).rule?.acceptsLate == false)
    }

    @Test func wordingOfNeedsAndGaps() {
        #expect(CourseGradesModel.needText(120) == "만점으로도 부족")
        #expect(CourseGradesModel.needText(-3) == "이미 확보")
        #expect(CourseGradesModel.needText(72.34) == "72.3% 필요")
        #expect(CourseGradesModel.needText(nil) == "남은 항목 없음")
        #expect(2.46.sigmas == "평균 +2.5σ")
        #expect(0.04.sigmas == "평균")
        #expect(8.0.points == "평균 +8점")
        #expect((-1.5).points == "평균 -1.5점")
        #expect(Aggregation.bestOf(2).label == "상위 2회")
    }
}

@MainActor
struct GradeEditingModelTests {
    let device = UUID()

    @Test func aScoreNeedsNumbersAndSaysHowFarFromTheMean() throws {
        let workspace = try fixtureWorkspace()
        let course = try #require(workspace.courses.first)
        let model = ScoreEntryModel(
            workspace: workspace, course: course,
            entry: ScoreEntry(device: device, at: .now, componentId: UUID(), title: "", score: 0, max: 10))
        #expect(model.isNew && model.score.isEmpty && !model.valid)
        #expect(model.sheetTitle == "점수 추가" && model.confirmTitle == "추가")
        model.score = "8"
        #expect(model.valid)
        model.mean = "x"
        #expect(!model.valid)
        model.mean = "6"
        #expect(model.meanDetail == "평균 +2점, 표준편차는 없으면 비워 둡니다")
        model.stdDev = "2"
        #expect(model.meanDetail == "평균 +1.0σ")
        #expect(model.medianDetail == "공개되면 넣어 한쪽으로 기운 분포를 반영합니다")
        model.median = "y"
        #expect(!model.valid)
        model.median = "8"
        #expect(model.valid && model.medianDetail == "중앙값 이상, 상위 50% 안")
        model.median = "8.5"
        #expect(model.medianDetail == "중앙값 아래, 상위 50% 밖")
    }

    @Test func theCountMenuKeepsTheRule() throws {
        let workspace = try fixtureWorkspace()
        let course = try #require(workspace.courses.first)
        let model = ComponentModel(
            workspace: workspace, course: course,
            component: GradeComponent(device: device, at: .now, name: " ", weight: 10, aggregation: .dropLowest(1)))
        #expect(model.invalid)
        model.countValue = 3
        #expect(model.aggregation == .dropLowest(3) && model.countLabel == "제외할 횟수")
        model.aggregation = .bestOf(2)
        model.countValue = 4
        #expect(model.aggregation == .bestOf(4) && model.countLabel == "반영할 횟수")
        model.aggregation = .single
        #expect(model.count == nil)
    }

    @Test func policyRejectsOutOfRangeShares() throws {
        let workspace = try fixtureWorkspace()
        var catalog = workspace.catalog
        catalog.letterGrades = [
            LetterGrade(device: device, at: .now, symbol: "A0", points: 4, countsInGpa: true, countsInCredits: true),
            LetterGrade(device: device, at: .now, symbol: "F", points: 0, countsInGpa: true, countsInCredits: false),
        ]
        workspace.saveCatalog(catalog)
        let course = try #require(workspace.courses.first)
        let model = PolicyModel(workspace: workspace, course: course)

        model.topShare = "100"
        #expect(model.invalid)
        model.topShare = "30"
        model.lates = "0"
        #expect(model.invalid)
        model.lates = ""
        model.ratio = "75"
        #expect(!model.invalid)
        model.caps = []
        model.addCap()
        #expect(model.caps.map(\.absences) == [6])
        #expect(model.caps.first?.maxGrade == catalog.letterGrades[1].id)
    }
}
