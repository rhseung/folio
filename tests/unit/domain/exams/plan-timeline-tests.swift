import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

// 계획 화면의 날짜 칸은 그날 한 만큼 찬다(#578 "날마다 그날 한 양"). 항목 하나가 1이고, 칸의 전체는 그날에 놓였던 항목의 몫이다.
struct PlanTimelineTests {
    struct Planned {
        var course: PlanCourse
        var set: ProblemSet
        var booklet: Booklet
        var hallRead: ExamPlanItem
        var hallSolve: ExamPlanItem
        var pathsRead: ExamPlanItem
    }

    // 기간은 12/8부터 12/10이고 시험은 12/14다. Hall의 정리는 12/8에 정독과 문제풀이(문제 다섯인 문제집), 증가 경로는 12/9에 정독이다.
    func planned() -> Planned {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리"), paths = course.noteId("기말 10 증가 경로")
        let set = ProblemSet(
            device: course.device, at: course.made, title: "HW06", source: .assignment,
            problems: (1...5).map { Problem(number: "\($0)", unitIds: [course.hall.id]) })
        let booklet = Booklet(device: course.device, at: course.made, noteId: hall, kind: .solve, problems: set.problems.map(\.id))
        course.sets = [set]
        course.booklets = [booklet]
        let items = [
            ExamPlanItem(day: PlanCourse.day(12, 8), target: .note(hall, .read)),
            ExamPlanItem(day: PlanCourse.day(12, 8), target: .note(hall, .solve)),
            ExamPlanItem(day: PlanCourse.day(12, 9), target: .note(paths, .read)),
        ]
        course.exam.plan = items
        course.exam.planPeriod = ExamPlanPeriod(start: PlanCourse.day(12, 8), end: PlanCourse.day(12, 10))
        return Planned(course: course, set: set, booklet: booklet, hallRead: items[0], hallSolve: items[1], pathsRead: items[2])
    }

    func grade(_ p: Planned, _ index: Int, at date: Date) -> (at: Date, event: ProblemSolveEvent) {
        (
            date,
            ProblemSolveEvent(
                setId: p.set.id, problemId: p.set.problems[index].id, mode: .handwriting, runId: p.booklet.id, verdict: .correct,
                basis: .solution)
        )
    }

    func check(_ item: ExamPlanItem, at date: Date, done: Bool = true) -> (at: Date, event: PlanCheckEvent) {
        (date, PlanCheckEvent(itemId: item.id, done: done))
    }

    func timeline(_ course: PlanCourse, now: Date, log: StudyLog = StudyLog()) -> PlanTimeline {
        PlanTimeline([course.study(now: now, log: log)], now: now, settings: Settings(), calendar: PlanCourse.calendar)
    }

    func fraction(_ timeline: PlanTimeline, _ month: Int, _ day: Int) -> Double {
        timeline.lanes.first?.cells.first { $0.day == PlanCourse.day(month, day) }?.fraction ?? -1
    }

    // MARK: The board

    @Test func aLaneRunsFromThePeriodsFirstDayToTheExam() {
        var p = planned()
        p.course.exam.planPeriod?.after = .mock
        p.course.exam.plan.append(ExamPlanItem(day: PlanCourse.day(12, 11), target: .mock))
        let timeline = timeline(p.course, now: PlanCourse.at(12, 8, 10))
        #expect(timeline.days == (8...14).map { PlanCourse.day(12, $0) })
        let lane = timeline.lanes[0]
        #expect(lane.examId == p.course.exam.id && lane.examDay == PlanCourse.day(12, 14) && lane.examTitle == "기말고사")
        // 기간의 사흘, 모의고사 하루, 비운 이틀, 시험 날이다.
        #expect(lane.cells.map(\.kind) == [.study, .study, .study, .mock, .off, .off, .exam])
        #expect(lane.cells.map(\.day) == timeline.days && lane.cells.allSatisfy { $0.fraction == 0 })
        #expect(lane.notes == PlanProgress(done: 0, total: 2))
    }

    @Test func aDayFillsWithTheShareDoneThatDay() {
        let p = planned()
        // 12/8에 정독을 체크하고 문제 다섯 가운데 둘을 채점받았다. 그날 몫 2 가운데 1 + 0.4를 한 것이다.
        var log = StudyLog(solves: [grade(p, 0, at: PlanCourse.at(12, 8, 10)), grade(p, 1, at: PlanCourse.at(12, 8, 11))])
        log.checks = [check(p.hallRead, at: PlanCourse.at(12, 8, 9))]
        let first = timeline(p.course, now: PlanCourse.at(12, 8, 20), log: log)
        #expect(abs(fraction(first, 12, 8) - 0.7) < 1e-9 && fraction(first, 12, 9) == 0)
        #expect(first.lanes[0].notes == PlanProgress(done: 0, total: 2))

        // 12/9에 남은 셋을 채점받고 증가 경로의 정독도 체크했다. 12/8의 칸은 그날 한 만큼으로 남고, 12/9는 제 몫을 넘겨 했어도 다 찬 칸이다.
        log.solves += (2...4).map { grade(p, $0, at: PlanCourse.at(12, 9, 10)) }
        log.checks.append(check(p.pathsRead, at: PlanCourse.at(12, 9, 11)))
        let second = timeline(p.course, now: PlanCourse.at(12, 9, 20), log: log)
        #expect(abs(fraction(second, 12, 8) - 0.7) < 1e-9 && fraction(second, 12, 9) == 1)
        #expect(second.lanes[0].notes == PlanProgress(done: 2, total: 2))
    }

    @Test func aPostponedStageLeavesWhatWasDoneOnTheDayItLeft() {
        var p = planned()
        // 문제풀이를 다섯 가운데 셋 내고 미뤘다. 정독은 하지 않았다.
        var log = StudyLog(solves: (0...2).map { grade(p, $0, at: PlanCourse.at(12, 8, 10)) })
        let before = timeline(p.course, now: PlanCourse.at(12, 8, 20), log: log)
        p.course.exam.postponePlan([p.hallSolve.id], today: PlanCourse.day(12, 8))
        let after = timeline(p.course, now: PlanCourse.at(12, 8, 21), log: log)
        // 그날 몫 2(정독 1, 문제풀이 1) 가운데 0.6이다. 미뤄도 그 칸은 그대로다.
        #expect(abs(fraction(before, 12, 8) - 0.3) < 1e-9 && fraction(after, 12, 8) == fraction(before, 12, 8))

        // 다음 날 남은 둘을 내도 12/8은 0.3으로 남는다. 12/9의 몫은 증가 경로의 정독 1, 오늘에 얹힌 Hall의 정독 1, 미뤄 온 0.4다.
        log.solves += (3...4).map { grade(p, $0, at: PlanCourse.at(12, 9, 10)) }
        let next = timeline(p.course, now: PlanCourse.at(12, 9, 20), log: log)
        #expect(abs(fraction(next, 12, 8) - 0.3) < 1e-9)
        #expect(abs(fraction(next, 12, 9) - 0.4 / 2.4) < 1e-9)
    }

    @Test func anItemLeftBehindCountsOnItsDayAndOnToday() {
        let p = planned()
        // 12/8에 아무것도 하지 않고 12/9가 됐다. 12/8의 두 항목은 오늘의 줄에 얹힌다.
        var log = StudyLog(checks: [check(p.pathsRead, at: PlanCourse.at(12, 9, 10))])
        let late = timeline(p.course, now: PlanCourse.at(12, 9, 12), log: log)
        // 오늘 몫은 제 항목 1과 얹힌 2이고, 그 가운데 1을 했다.
        #expect(fraction(late, 12, 8) == 0 && abs(fraction(late, 12, 9) - 1.0 / 3) < 1e-9)

        // 얹힌 항목을 오늘 끝내도 12/8은 아무것도 하지 않은 날로 남는다.
        log.checks += [check(p.hallRead, at: PlanCourse.at(12, 9, 13)), check(p.hallSolve, at: PlanCourse.at(12, 9, 14))]
        let caught = timeline(p.course, now: PlanCourse.at(12, 9, 15), log: log)
        #expect(fraction(caught, 12, 8) == 0 && fraction(caught, 12, 9) == 1)
    }

    @Test func aDayWhoseItemsWereDoneEarlierIsFull() {
        let p = planned()
        // 12/9의 정독을 12/8에 미리 끝냈다.
        let log = StudyLog(checks: [check(p.pathsRead, at: PlanCourse.at(12, 8, 10))])
        let timeline = timeline(p.course, now: PlanCourse.at(12, 8, 12), log: log)
        // 12/8은 한 몫 1과 남은 제 몫 2다. 12/9는 남은 것이 없고, 12/10은 놓인 것이 없다.
        #expect(abs(fraction(timeline, 12, 8) - 1.0 / 3) < 1e-9 && fraction(timeline, 12, 9) == 1 && fraction(timeline, 12, 10) == 0)
    }

    @Test func aCheckBeforeTheDayBoundaryBelongsToTheDayBefore() {
        let p = planned()
        // 12/9 03:59는 하루 경계(04:00) 전이라 12/8 공부일이고, 04:00부터가 12/9다.
        let early = timeline(
            p.course, now: PlanCourse.at(12, 9, 5), log: StudyLog(checks: [check(p.hallRead, at: PlanCourse.at(12, 9, 3, 59))]))
        #expect(fraction(early, 12, 8) == 0.5 && fraction(early, 12, 9) == 0)
        let onTime = timeline(
            p.course, now: PlanCourse.at(12, 9, 5), log: StudyLog(checks: [check(p.hallRead, at: PlanCourse.at(12, 9, 4))]))
        #expect(fraction(onTime, 12, 8) == 0 && abs(fraction(onTime, 12, 9) - 1.0 / 3) < 1e-9)
    }

    @Test func checkingAgainKeepsTheFirstDay() {
        let p = planned()
        // 체크를 풀었다가 다시 하면 다시 한 날이고, 체크된 채로 한 번 더 적히면(저절로 체크) 처음 체크한 날이다.
        let twice = StudyLog(checks: [
            check(p.hallRead, at: PlanCourse.at(12, 8, 9)), check(p.hallRead, at: PlanCourse.at(12, 9, 9)),
        ])
        #expect(p.course.study(now: PlanCourse.at(12, 9, 10), log: twice).daily(of: p.hallRead).days == [PlanCourse.day(12, 8): 1])
        let again = StudyLog(checks: [
            check(p.hallRead, at: PlanCourse.at(12, 8, 9)), check(p.hallRead, at: PlanCourse.at(12, 8, 10), done: false),
            check(p.hallRead, at: PlanCourse.at(12, 9, 9)),
        ])
        #expect(p.course.study(now: PlanCourse.at(12, 9, 10), log: again).daily(of: p.hallRead).days == [PlanCourse.day(12, 9): 1])
    }

    @Test func aHandCheckTakesTheRestOnTheDayItWasChecked() {
        let p = planned()
        // 문제 둘을 12/8에 채점받고 12/9에 손으로 체크했다. 체크한 뒤의 채점은 이미 끝낸 양이라 세지 않는다.
        var log = StudyLog(solves: [
            grade(p, 0, at: PlanCourse.at(12, 8, 10)), grade(p, 1, at: PlanCourse.at(12, 8, 11)),
            grade(p, 2, at: PlanCourse.at(12, 10, 10)),
        ])
        log.checks = [check(p.hallSolve, at: PlanCourse.at(12, 9, 9))]
        let daily = p.course.study(now: PlanCourse.at(12, 10, 12), log: log).daily(of: p.hallSolve)
        #expect(daily.days == [PlanCourse.day(12, 8): 2, PlanCourse.day(12, 9): 3] && daily.total == 5)
    }

    // MARK: Several exams

    @Test func lanesComeNearestExamFirstOverOneRangeOfDays() {
        let graph = planned().course
        var algebra = planned().course
        algebra.exam.title = "Quiz 3"
        algebra.exam.start = PlanCourse.at(12, 11, 9)
        algebra.exam.end = PlanCourse.at(12, 11, 10)
        algebra.exam.planPeriod = ExamPlanPeriod(start: PlanCourse.day(12, 6), end: PlanCourse.day(12, 9))
        // 계획이 없거나 기간을 정하지 않은 시험은 줄이 없다.
        var empty = PlanCourse()
        empty.exam.plan = []
        let now = PlanCourse.at(12, 8, 10)
        let timeline = PlanTimeline(
            [graph, algebra, empty].map { $0.study(now: now) }, now: now, settings: Settings(), calendar: PlanCourse.calendar)
        #expect(timeline.lanes.map(\.examTitle) == ["Quiz 3", "기말고사"])
        #expect(timeline.lanes.map(\.courseId) == [algebra.course.id, graph.course.id])
        #expect(timeline.days.first == PlanCourse.day(12, 6) && timeline.days.last == PlanCourse.day(12, 14))
        #expect(timeline.lanes.allSatisfy { $0.cells.map(\.day) == timeline.days })
        // 다른 시험의 날은 이 시험의 칸이 아니다.
        #expect(timeline.lanes[0].cells.last?.kind == .off && timeline.lanes[1].cells.first?.kind == .off)
        #expect(PlanTimeline([], now: now, settings: Settings(), calendar: PlanCourse.calendar).isEmpty)
    }

    @Test func anExamThatIsOverHasNoLane() {
        let p = planned()
        #expect(timeline(p.course, now: PlanCourse.at(12, 14, 12)).isEmpty)
    }

    // MARK: Properties

    @Test func cellsStayBetweenEmptyAndFullAndAddUpToTheProgress() async {
        let p = planned()
        let items = [p.hallRead, p.hallSolve, p.pathsRead]
        let start = PlanCourse.at(12, 8, 4)
        // 채점과 체크가 기간 시작에서 몇 시간 떨어진 때인지, 어느 문제와 항목인지, 그리고 미루는 항목이다.
        await propertyCheck(
            input: Gen.int(in: -30...130).array(of: 0...12), Gen.int(in: 0...4).array(of: 12), Gen.int(in: 0...130).array(of: 0...6),
            Gen.int(in: 0...2).array(of: 6), Gen.bool.array(of: 6), Gen.int(in: 0...3)
        ) { gradeHours, picks, checkHours, targets, dones, postponed in
            var course = p.course
            var log = StudyLog(
                solves: gradeHours.enumerated().map { i, h in grade(p, picks[i], at: start.addingTimeInterval(Double(h) * 3600)) })
            log.checks = checkHours.enumerated().map { i, h in
                check(items[targets[i]], at: start.addingTimeInterval(Double(h) * 3600), done: dones[i])
            }
            if postponed < items.count { course.exam.postponePlan([items[postponed].id], today: PlanCourse.day(12, 9)) }
            let now = PlanCourse.at(12, 13, 20)
            let study = course.study(now: now, log: log)
            let timeline = PlanTimeline([study], now: now, settings: Settings(), calendar: PlanCourse.calendar)
            let lane = timeline.lanes[0]
            #expect(lane.cells.count == timeline.days.count)
            #expect(lane.cells.allSatisfy { 0 <= $0.fraction && $0.fraction <= 1 })
            #expect(lane.cells.last?.kind == .exam && lane.cells.filter { $0.kind == .exam }.count == 1)
            for item in course.exam.plan {
                let daily = study.daily(of: item)
                // 날마다 한 양을 더하면 항목의 진행이고, 전체를 넘지 않는다.
                #expect(daily.days.values.reduce(0, +) == study.progress(of: item).done && daily.total == study.progress(of: item).total)
                #expect(daily.days.values.allSatisfy { $0 > 0 } && study.progress(of: item).done <= daily.total)
                #expect(daily.days.keys.allSatisfy { $0 <= study.today })
            }
            // 모두 끝낸 계획에서는 마지막으로 한 날부터의 칸에 남은 것이 없다. 그 앞의 칸은 그날 한 만큼으로 남는다.
            if course.exam.plan.allSatisfy(study.isDone), let last = course.exam.plan.flatMap({ study.daily(of: $0).days.keys }).max() {
                let homes = Set(course.exam.plan.flatMap { [$0.day] + [$0.postponedFrom].compactMap { $0 } })
                #expect(lane.cells.filter { homes.contains($0.day) && $0.day >= last }.allSatisfy { $0.fraction == 1 })
            }
        }
    }

    @Test func postponingNeverChangesTheDayItLeaves() async {
        let p = planned()
        let items = [p.hallRead, p.hallSolve]
        await propertyCheck(input: Gen.int(in: 0...5), Gen.bool, Gen.int(in: 0...1)) { graded, read, moved in
            var log = StudyLog(solves: (0..<graded).map { grade(p, $0, at: PlanCourse.at(12, 8, 10)) })
            if read { log.checks = [check(p.hallRead, at: PlanCourse.at(12, 8, 9))] }
            let now = PlanCourse.at(12, 8, 20)
            let before = timeline(p.course, now: now, log: log)
            var course = p.course
            course.exam.postponePlan([items[moved].id], today: PlanCourse.day(12, 8))
            #expect(fraction(timeline(course, now: now, log: log), 12, 8) == fraction(before, 12, 8))
        }
    }
}
