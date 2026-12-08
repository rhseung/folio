import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

// 증명과 문제풀이의 진행은 그 노트의 문제집에 든 문제 가운데 그 문제집으로 채점받은 문제이고, 어제 오답의 진행은 다시 풀어 맞힌
// 문제다(#578 "진행").
struct BookletProgressTests {
    struct Planned {
        var course: PlanCourse
        var proof: ExamPlanItem
        var solve: ExamPlanItem
        var set: ProblemSet
        var booklet: Booklet
    }

    // 12/8에 놓아 기간이 12/8부터인 계획과, Hall의 정리 노트의 문제풀이 문제집이다. 증명 문제집은 만들지 않았다.
    func planned(problems: Int = 4) throws -> Planned {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        let set = ProblemSet(
            device: course.device, at: course.made, title: "HW06", source: .assignment,
            problems: (1...problems).map { Problem(number: "\($0)", unitIds: [course.hall.id]) })
        let booklet = Booklet(device: course.device, at: course.made, noteId: hall, kind: .solve, problems: set.problems.map(\.id))
        course.sets = [set]
        course.booklets = [booklet]
        let placed = try #require(
            course.study(now: PlanCourse.at(12, 8)).place(course.exam, proofs: [hall], settings: Settings(), calendar: PlanCourse.calendar))
        course.exam.plan = placed.plan
        course.exam.planPeriod = placed.period
        course.exam.planBasis = placed.basis
        let proof = try #require(course.exam.plan.first { $0.target == .note(hall, .proof) })
        let solve = try #require(course.exam.plan.first { $0.target == .note(hall, .solve) })
        return Planned(course: course, proof: proof, solve: solve, set: set, booklet: booklet)
    }

    // `booklet`이 nil이면 문제집 밖에서 받은 채점이다.
    func grade(
        _ problem: Problem, of set: ProblemSet, in booklet: Booklet?, at date: Date, _ verdict: Verdict = .correct
    ) -> (at: Date, event: ProblemSolveEvent) {
        (
            date,
            ProblemSolveEvent(
                setId: set.id, problemId: problem.id, mode: .handwriting, runId: booklet?.id, verdict: verdict, basis: .solution)
        )
    }

    // MARK: Proof and solve stages

    @Test func aStageCountsTheProblemsGradedInItsBookletSinceThePeriodStarted() throws {
        let p = try planned()
        let (course, set, booklet, q) = (p.course, p.set, p.booklet, p.set.problems)
        // 틀린 채점도 채점이다. 문제집 밖에서 푼 것과 기간 전날 채점받은 것은 세지 않는다.
        var solves = [
            grade(q[0], of: set, in: booklet, at: PlanCourse.at(12, 8, 10)),
            grade(q[1], of: set, in: booklet, at: PlanCourse.at(12, 9, 10), .wrong),
            grade(q[2], of: set, in: nil, at: PlanCourse.at(12, 8, 10)),
            grade(q[3], of: set, in: booklet, at: PlanCourse.at(12, 7, 20)),
        ]
        let study = course.study(now: PlanCourse.at(12, 9, 11), log: StudyLog(solves: solves))
        #expect(course.exam.planPeriod?.start == PlanCourse.day(12, 8))
        #expect(study.progress(of: p.solve) == PlanProgress(done: 2, total: 4) && !study.isDone(p.solve))
        #expect(study.progress(of: booklet, since: nil) == PlanProgress(done: 3, total: 4))
        #expect(study.gradeStart(of: booklet) == PlanCourse.day(12, 8))

        // 같은 문제를 다시 채점받아도 한 문제다. 남은 두 문제를 내면 단계가 끝난다.
        solves.append(grade(q[0], of: set, in: booklet, at: PlanCourse.at(12, 9, 12)))
        #expect(course.study(now: PlanCourse.at(12, 9, 13), log: StudyLog(solves: solves)).progress(of: p.solve).done == 2)
        solves += [
            grade(q[2], of: set, in: booklet, at: PlanCourse.at(12, 9, 14), .partial),
            grade(q[3], of: set, in: booklet, at: PlanCourse.at(12, 9, 14)),
        ]
        let done = course.study(now: PlanCourse.at(12, 9, 15), log: StudyLog(solves: solves))
        #expect(done.progress(of: p.solve) == PlanProgress(done: 4, total: 4) && done.isDone(p.solve))
        // 줄의 칩도 같은 값을 읽는다.
        #expect(
            done.planRows(of: course.exam).flatMap(\.steps).first { $0.item == p.solve.id }?.progress == PlanProgress(done: 4, total: 4))
    }

    @Test func aStageWithoutABookletIsCheckedByHand() throws {
        let p = try planned()
        let (course, proof) = (p.course, p.proof)
        // 문제풀이 문제집의 채점은 증명 단계를 채우지 않는다.
        let solves = p.set.problems.map { grade($0, of: p.set, in: p.booklet, at: PlanCourse.at(12, 8, 10)) }
        #expect(
            course.study(now: PlanCourse.at(12, 8, 20), log: StudyLog(solves: solves)).progress(of: proof)
                == PlanProgress(done: 0, total: 1))
        var log = StudyLog(solves: solves)
        log.checks = [(PlanCourse.at(12, 8, 19), PlanCheckEvent(itemId: proof.id, done: true))]
        let checked = course.study(now: PlanCourse.at(12, 8, 20), log: log)
        #expect(checked.progress(of: proof) == PlanProgress(done: 1, total: 1) && checked.isDone(proof))
    }

    @Test func checkingByHandCountsEveryProblem() throws {
        let p = try planned()
        var log = StudyLog(solves: [grade(p.set.problems[0], of: p.set, in: p.booklet, at: PlanCourse.at(12, 8, 10))])
        log.checks = [(PlanCourse.at(12, 8, 11), PlanCheckEvent(itemId: p.solve.id, done: true))]
        let study = p.course.study(now: PlanCourse.at(12, 8, 12), log: log)
        #expect(study.progress(of: p.solve) == PlanProgress(done: 4, total: 4) && study.isDone(p.solve))
        // 체크를 풀면 채점받은 만큼으로 돌아간다.
        log.checks.append((PlanCourse.at(12, 8, 13), PlanCheckEvent(itemId: p.solve.id, done: false)))
        #expect(p.course.study(now: PlanCourse.at(12, 8, 14), log: log).progress(of: p.solve) == PlanProgress(done: 1, total: 4))
    }

    @Test func aGradeBeforeTheDayBoundaryBelongsToTheDayBefore() throws {
        let p = try planned(problems: 2)
        // 12/8 03:59는 하루 경계(04:00) 전이라 12/7 공부일이고 기간 전이다. 04:00부터가 기간의 첫 공부일이다.
        let early = StudyLog(solves: [grade(p.set.problems[0], of: p.set, in: p.booklet, at: PlanCourse.at(12, 8, 3, 59))])
        #expect(p.course.study(now: PlanCourse.at(12, 8, 5), log: early).progress(of: p.solve) == PlanProgress(done: 0, total: 2))
        let onTime = StudyLog(solves: [grade(p.set.problems[0], of: p.set, in: p.booklet, at: PlanCourse.at(12, 8, 4, 0))])
        #expect(p.course.study(now: PlanCourse.at(12, 8, 5), log: onTime).progress(of: p.solve) == PlanProgress(done: 1, total: 2))
    }

    @Test func problemsThatLeftTheirSetAreNotCounted() throws {
        var p = try planned(problems: 2)
        // 문제집을 만든 뒤 묶음에서 지운 문제는 낼 수 없으므로 전체에서 뺀다. 남은 문제가 없으면 손으로 체크한다.
        p.course.booklets[0].problems.append(UUID())
        let log = StudyLog(solves: p.set.problems.map { grade($0, of: p.set, in: p.booklet, at: PlanCourse.at(12, 8, 10)) })
        #expect(p.course.study(now: PlanCourse.at(12, 8, 12), log: log).progress(of: p.solve) == PlanProgress(done: 2, total: 2))
        p.course.booklets[0].problems = [UUID()]
        #expect(p.course.study(now: PlanCourse.at(12, 8, 12), log: log).progress(of: p.solve) == PlanProgress(done: 0, total: 1))
    }

    @Test func progressNeverPassesTheBookletAndIgnoresGradesBeforeThePeriodOrOutsideIt() async throws {
        let p = try planned(problems: 6)
        let (course, set, booklet) = (p.course, p.set, p.booklet)
        let start = PlanCourse.at(12, 8, 4)
        // 채점마다 기간 시작에서 몇 시간 떨어진 때에 받았는지와 문제집으로 받았는지다. 음수는 기간 전이다.
        await propertyCheck(
            input: Gen.int(in: -72...72).array(of: 0...18), Gen.int(in: 0...5).array(of: 18), Gen.bool.array(of: 18), Gen.bool
        ) { hours, picks, inside, checked in
            let grades = hours.enumerated().map { i, h in
                grade(
                    set.problems[picks[i]], of: set, in: inside[i] ? booklet : nil, at: start.addingTimeInterval(Double(h) * 3600),
                    i.isMultiple(of: 2) ? .correct : .wrong)
            }
            var log = StudyLog(solves: grades)
            if checked { log.checks = [(start, PlanCheckEvent(itemId: p.solve.id, done: true))] }
            let progress = course.study(now: PlanCourse.at(12, 12), log: log).progress(of: p.solve)
            let counted = Set(hours.indices.filter { hours[$0] >= 0 && inside[$0] }.map { picks[$0] })
            #expect(progress.total == 6 && progress.done <= progress.total)
            #expect(progress.done == (checked ? 6 : counted.count))
            #expect(progress.isDone == (checked || counted.count == 6))
        }
    }

    // MARK: Yesterday's wrong answers

    func wrongCourse() -> (course: PlanCourse, set: ProblemSet) {
        var course = PlanCourse()
        let set = ProblemSet(
            device: course.device, at: course.made, title: "연습", source: .exercise,
            problems: (1...4).map { Problem(number: "\($0)", unitIds: [course.hall.id]) })
        course.sets = [set]
        return (course, set)
    }

    @Test func yesterdaysWrongAnswersFillByTheOnesSolvedRightToday() {
        let (course, set) = wrongCourse()
        let q = set.problems
        // 12/8에 셋을 틀렸다. 전체는 오늘이 시작할 때의 오답 셋이고, 오늘 틀린 4번은 내일의 어제 오답이다.
        var solves = [
            grade(q[0], of: set, in: nil, at: PlanCourse.at(12, 8, 10), .wrong),
            grade(q[1], of: set, in: nil, at: PlanCourse.at(12, 8, 10), .partial),
            grade(q[2], of: set, in: nil, at: PlanCourse.at(12, 8, 10), .wrong),
            grade(q[0], of: set, in: nil, at: PlanCourse.at(12, 9, 10)),
            grade(q[3], of: set, in: nil, at: PlanCourse.at(12, 9, 10), .wrong),
        ]
        let study = course.study(now: PlanCourse.at(12, 9, 11), log: StudyLog(solves: solves))
        #expect(study.wrongProgress == PlanProgress(done: 1, total: 3) && study.wrongLeft == 3)
        #expect(study.carriedWrong.map(\.problem.number) == ["1", "2", "3"])

        // 오늘 또 틀린 문제는 그 뒤에 맞혀도 다시 확인이라 채우지 않는다. 나머지를 모두 맞히면 줄이 끝난 줄로 남는다.
        solves += [
            grade(q[1], of: set, in: nil, at: PlanCourse.at(12, 9, 12), .wrong),
            grade(q[1], of: set, in: nil, at: PlanCourse.at(12, 9, 13)),
        ]
        #expect(course.study(now: PlanCourse.at(12, 9, 14), log: StudyLog(solves: solves)).wrongProgress == PlanProgress(done: 1, total: 3))
        solves.append(grade(q[2], of: set, in: nil, at: PlanCourse.at(12, 9, 15)))
        let later = course.study(now: PlanCourse.at(12, 9, 16), log: StudyLog(solves: solves))
        #expect(later.wrongProgress == PlanProgress(done: 2, total: 3) && later.wrongRow?.isDone == false)

        // 다음 날의 전체는 그날이 시작할 때의 오답이다: 다시 확인인 2번과 12/9에 틀린 4번이다.
        let next = course.study(now: PlanCourse.at(12, 10, 9), log: StudyLog(solves: solves))
        #expect(next.wrongProgress == PlanProgress(done: 0, total: 2) && next.carriedWrong.map(\.problem.number) == ["2", "4"])
        solves += [
            grade(q[1], of: set, in: nil, at: PlanCourse.at(12, 10, 10)), grade(q[3], of: set, in: nil, at: PlanCourse.at(12, 10, 10)),
        ]
        let fixed = course.study(now: PlanCourse.at(12, 10, 11), log: StudyLog(solves: solves))
        #expect(fixed.wrongProgress == PlanProgress(done: 2, total: 2) && fixed.wrongRow?.isDone == true && fixed.wrongLeft == 0)
        #expect(course.study(now: PlanCourse.at(12, 11, 9), log: StudyLog(solves: solves)).wrongRow == nil)
    }

    @Test func aRightAnswerBeforeTheDayBoundaryIsStillTheDayItWasWrong() {
        let (course, set) = wrongCourse()
        let wrong = grade(set.problems[0], of: set, in: nil, at: PlanCourse.at(12, 8, 23), .wrong)
        // 12/9 03:59는 아직 12/8 공부일이라 다시 확인으로 남고, 12/9의 어제 오답에 그대로 있다.
        let early = StudyLog(solves: [wrong, grade(set.problems[0], of: set, in: nil, at: PlanCourse.at(12, 9, 3, 59))])
        #expect(course.study(now: PlanCourse.at(12, 9, 5), log: early).wrongProgress == PlanProgress(done: 0, total: 1))
        // 04:00은 12/9 공부일이라 오답에서 빠진다.
        let onTime = StudyLog(solves: [wrong, grade(set.problems[0], of: set, in: nil, at: PlanCourse.at(12, 9, 4, 0))])
        #expect(course.study(now: PlanCourse.at(12, 9, 5), log: onTime).wrongProgress == PlanProgress(done: 1, total: 1))
        // 경계 전에는 12/8이 오늘이라, 그날 틀린 문제는 아직 어제 오답이 아니다.
        #expect(course.study(now: PlanCourse.at(12, 9, 3, 59), log: StudyLog(solves: [wrong])).wrongProgress.total == 0)
    }

    @Test func wrongProgressStartsFromWhatWasWrongWhenTheDayBegan() async {
        let (course, set) = wrongCourse()
        let dayStart = PlanCourse.at(12, 10, 4)
        // 채점마다 오늘의 경계에서 몇 시간 떨어진 때인지다. 음수는 어제까지다.
        await propertyCheck(input: Gen.int(in: -96...18).array(of: 0...16), Gen.int(in: 0...3).array(of: 16), Gen.bool.array(of: 16)) {
            hours, picks, right in
            let all = hours.enumerated().map { i, h in
                grade(
                    set.problems[picks[i]], of: set, in: nil, at: dayStart.addingTimeInterval(Double(h) * 3600),
                    right[i] ? .correct : .wrong)
            }
            let now = PlanCourse.at(12, 10, 23)
            let study = course.study(now: now, log: StudyLog(solves: all))
            let before = course.study(now: now, log: StudyLog(solves: all.filter { $0.at < dayStart }))
            let progress = study.wrongProgress
            // 전체는 오늘 푼 것을 빼고 본 오답과 같고, 오늘 푼 것이 없으면 한 것도 없다.
            #expect(progress.total == before.wrongLeft && before.wrongProgress == PlanProgress(done: 0, total: before.wrongLeft))
            #expect(progress.done <= progress.total)
            #expect(progress.left == study.carriedWrong.count { $0.status.needsWork })
            // 오늘 맞힌 적이 없는 문제는 채우지 않는다.
            let rightToday = Set(hours.indices.filter { hours[$0] >= 0 && right[$0] }.map { set.problems[picks[$0]].id })
            #expect(study.carriedWrong.filter { !$0.status.needsWork }.allSatisfy { rightToday.contains($0.problem.id) })
        }
    }
}
