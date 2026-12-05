import FolioActions
import FolioCore
import FolioDomain
import Foundation
import Testing

@testable import Folio

// 계획 화면(`folio://plan`)은 이번 학기 모든 과목의 계획을 한 판으로 보인다. 바탕은 `PlanModelTests.planned()`의 그래프 이론이다.
// 기말은 열흘 뒤이고 오늘부터 나흘에 놓았다.
@MainActor
struct PlanTermTests {
    @Test func theScreenShowsEveryCoursesRowsOverATimeline() throws {
        let p = try PlanModelTests().planned()
        let model = PlanModel(workspace: p.workspace, scope: .term)
        let today = p.workspace.today
        let board = model.board
        #expect(model.showsCourse && model.showsNext && model.showsTimeline && model.fillsPage && !model.addsTasks)
        #expect(board.today.map(\.title) == ["정리 노트 만들기", "01 정독, 증명 및 문제풀이"] && board.next.map(\.day) == [today.adding(days: 2)])
        #expect(model.detail(board.today[1]) == "Hall의 정리, 그래프 이론" && model.shows(board, model.periods))

        // 판은 기간의 첫날부터 시험 날까지다. 기간은 나흘이고 그 뒤는 비웠다.
        let timeline = model.timeline
        let examDay = model.dayLabel(today.adding(days: 10))
        let lane = try #require(timeline.lanes.first)
        #expect(timeline.days == (0...10).map { today.adding(days: $0) } && timeline.lanes.count == 1 && lane.examId == p.exam)
        #expect(lane.cells.map(\.kind) == [.study, .study, .study, .study, .off, .off, .off, .off, .off, .off, .exam])
        #expect(model.laneTitle(lane) == "그래프 이론" && model.laneDetail(lane) == "기말고사 \(examDay), 노트 0/2")
        #expect(model.summary(board, timeline) == "시험 1, 오늘 노트 1")
        #expect(model.timelineNote(timeline) == model.dayLabel(today) + " – " + examDay)

        // 머리는 달을 첫 칸에만 적는다. 11/4는 수요일이다.
        let labels = model.dayLabels(timeline)
        #expect(labels.map(\.number) == (4...14).map { "\($0)" } && labels.map(\.month) == ["11월"] + Array(repeating: nil, count: 10))
        #expect(labels.map(\.isToday) == [true] + Array(repeating: false, count: 10))
        #expect(labels.first?.weekday == "수" && model.timelineStart(timeline) == today)

        // 기간 행은 과목 이름이 제목이고 시험이 둘째 줄이다. 과목의 공부 탭에서는 시험이 제목이다.
        let period = try #require(model.periods.first)
        #expect(period.title == "그래프 이론" && period.detail == "기말고사 \(examDay)")
        let inCourse = PlanModel(workspace: p.workspace, scope: .course(graphTheory))
        #expect(inCourse.periods.first?.title == "기말고사 \(examDay)" && inCourse.periods.first?.detail == nil)
        #expect(!inCourse.showsTimeline && inCourse.timeline.isEmpty)
    }

    @Test func checkingAStepFillsTodaysCellAndPostponingKeepsIt() throws {
        let p = try PlanModelTests().planned()
        let model = PlanModel(workspace: p.workspace, scope: .term)
        // 오늘의 몫은 노트 만들기와 Hall의 정리의 세 단계다. 정독을 체크하면 넷 가운데 하나다.
        let hall = try #require(model.board.today.last)
        model.toggle(hall.steps[0], in: hall)
        #expect(model.timeline.lanes.first?.cells.first?.fraction == 0.25)
        // 남은 증명과 문제풀이를 미뤄도 오늘의 칸은 그대로이고, 내일의 칸은 아직 비어 있다.
        model.postpone(try #require(model.board.today.last))
        let cells = try #require(model.timeline.lanes.first?.cells)
        #expect(cells[0].fraction == 0.25 && cells[1].fraction == 0 && cells[1].kind == .study)
    }

    @Test func examsOfSeveralCoursesStandNearestFirstAndTheirPeriodsAreEditedHere() throws {
        let p = try PlanModelTests().planned()
        let workspace = p.workspace
        let today = workspace.today
        // 가을학기의 다른 과목이다. 지난 학기의 과목은 이 화면에 들지 않는다.
        let robotics = try #require(workspace.currentCourses.first { $0.title == "로봇공학" }).id
        let unit = try #require(workspace.run(UnitAdd(course: robotics, title: "순기구학"))?.made)
        let start = try #require(today.adding(days: 6).date(in: workspace.calendar)).addingTimeInterval(13 * 3600)
        let quiz = try #require(workspace.run(ExamAdd(course: robotics, title: "Quiz 3", start: start, scope: [unit]))?.made)
        workspace.run(NoteAdd(course: robotics, title: "퀴즈 01 순기구학", kind: .unit, body: "# 순기구학\n", units: [unit]))
        workspace.run(ExamPlanMake(course: robotics, exam: quiz, start: today.adding(days: 1), end: today.adding(days: 4)))

        let model = PlanModel(workspace: workspace, scope: .term)
        let timeline = model.timeline
        // 엿새 뒤의 퀴즈가 열흘 뒤의 기말보다 위다. 기간 행도 같은 차례다.
        #expect(timeline.lanes.map(\.examId) == [quiz, p.exam])
        #expect(model.periods.map(\.exam.id) == [quiz, p.exam] && model.periods.map(\.title) == ["로봇공학", "그래프 이론"])
        #expect(model.summary(model.board, timeline) == "시험 2, 오늘 노트 1")
        #expect(timeline.days.first == today && timeline.days.last == today.adding(days: 10))
        #expect(Array(timeline.lanes[0].cells.map(\.kind).prefix(7)) == [.off, .study, .study, .study, .study, .off, .exam])
        // 다음 날들의 카드는 두 과목의 줄을 함께 담는다.
        #expect(model.board.next.first?.rows.map(\.courseId) == [robotics])

        // 끝낼 날을 당기면 다시 놓이고 타임라인의 기간도 줄어든다.
        let period = try #require(model.periods.first)
        model.setEnd(try #require(today.adding(days: 2).date(in: workspace.calendar)), of: period)
        #expect(model.timeline.lanes[0].period.end == today.adding(days: 2))
        #expect(Array(model.timeline.lanes[0].cells.map(\.kind).prefix(4)) == [.off, .study, .study, .off])
    }

    @Test func aCourseWithTwoPlannedExamsGetsALaneEachAndNamesTheExamOnItsRows() throws {
        let p = try PlanModelTests().planned()
        let today = p.workspace.today
        let start = try #require(today.adding(days: 5).date(in: p.workspace.calendar)).addingTimeInterval(13 * 3600)
        let quiz = try #require(p.workspace.run(ExamAdd(course: graphTheory, title: "Quiz 2", start: start, scope: [p.coloring]))?.made)
        p.workspace.run(ExamPlanMake(course: graphTheory, exam: quiz, start: today, end: today.adding(days: 2)))
        let model = PlanModel(workspace: p.workspace, scope: .term)
        #expect(model.timeline.lanes.map(\.examTitle) == ["Quiz 2", "기말고사"])
        #expect(model.periods.map(\.title) == ["그래프 이론", "그래프 이론"])
        #expect(model.periods.first?.detail == "Quiz 2 " + model.dayLabel(today.adding(days: 5)))
        let details = model.board.today.map(model.detail)
        #expect(details.contains { $0.contains("Quiz 2") } && details.contains { $0.contains("기말고사") })
    }

    @Test func aTermWithoutPlansShowsNothing() throws {
        let workspace = try fixtureWorkspace()
        workspace.pinnedNow = workspace.calendar.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 11, minute: 20))
        let model = PlanModel(workspace: workspace, scope: .term)
        let board = model.board
        #expect(model.timeline.isEmpty && model.periods.isEmpty && !model.shows(board, model.periods))
        #expect(model.summary(board, model.timeline) == nil && model.timelineNote(model.timeline).isEmpty)
        #expect(model.timelineStart(model.timeline) == nil)
    }
}
