import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

struct RetakeStandingTests {
    let f = GradeFixture()

    // 2026 가을에 F, A0, B0를 받고 2029 가을에 F 과목을 다시 들어 B+를 받는다.
    @Test func aRetakeThatEarnsCreditsTurnsTheFirstGradeIntoR() throws {
        let fall = f.semester(2026, .fall), later = f.semester(2029, .fall)
        let failed = f.course("그래프", in: fall, "F")
        var again = f.course("그래프 재수강", in: later, "B+")
        again.retakeOf = failed.id
        let courses = [failed, f.course("선대", in: fall, "A0"), f.course("네트워크", in: fall, "B0"), again, f.course("확률", in: later, "A0")]

        // 재수강 전: (0 + 12 + 9) / 9.
        let before = GPACalculator.semester(
            fall, courses: GPACalculator.settled([courses[0], courses[1], courses[2]], catalog: f.catalog), catalog: f.catalog)
        #expect(before.effectiveCredits == 9 && abs((before.gpa ?? .nan) - 21.0 / 9) < 1e-9)

        let settled = GPACalculator.settled(courses, catalog: f.catalog)
        #expect(f.catalog.grade(settled[0].finalGrade)?.symbol == "R")
        // 처음 학기는 F가 빠져 (12 + 9) / 6 = 3.5, 재수강 학기는 (10.5 + 12) / 6 = 3.75다.
        let first = GPACalculator.semester(fall, courses: settled, catalog: f.catalog)
        #expect(first.effectiveCredits == 6 && first.totalCredits == 6 && first.gpa == 3.5)
        #expect(GPACalculator.semester(later, courses: settled, catalog: f.catalog).gpa == 3.75)
        // 누적은 (21 + 22.5) / 12 = 3.625다.
        #expect(GPACalculator.cumulative(semesters: [fall, later], courses: settled, catalog: f.catalog).gpa == 3.625)
    }

    @Test func aLowerRetakeKeepsTheFirstGrade() {
        let fall = f.semester(2026, .fall), later = f.semester(2029, .fall)
        let first = f.course("그래프", in: fall, "C0")
        var again = f.course("그래프 재수강", in: later, "D0")
        again.retakeOf = first.id
        let settled = GPACalculator.settled([first, again, f.course("확률", in: later, "A0")], catalog: f.catalog)
        #expect(f.catalog.grade(settled[0].finalGrade)?.symbol == "C0")
        #expect(f.catalog.grade(settled[1].finalGrade)?.symbol == "R")
        // 재수강 학기는 A0만 남고, 재수강 과목의 학점도 세지 않는다.
        let term = GPACalculator.semester(later, courses: settled, catalog: f.catalog)
        #expect(term.gpa == 4 && term.totalCredits == 3)
    }

    @Test func aRetakeWithoutAGradeChangesNothingUntilAnExpectedGradeIsCounted() {
        let fall = f.semester(2026, .fall), later = f.semester(2029, .fall)
        let failed = f.course("그래프", in: fall, "F")
        var again = f.course("그래프 재수강", in: later)
        again.retakeOf = failed.id
        again.expectedGrade = f.grade("B+")
        let courses = [failed, again]
        #expect(GPACalculator.settled(courses, catalog: f.catalog) == courses)
        let expected = GPACalculator.settled(courses, catalog: f.catalog, expected: true)
        #expect(f.catalog.grade(expected[0].finalGrade)?.symbol == "R" && expected[1].finalGrade == f.grade("B+"))
        // 확정 성적이 있는 과목은 가정 성적을 쓰지 않는다.
        var graded = f.course("선대", in: fall, "A0")
        graded.expectedGrade = f.grade("F")
        #expect(GPACalculator.settled([graded], catalog: f.catalog, expected: true)[0].finalGrade == f.grade("A0"))
    }

    @Test func passFailRetakesGoToTheOneThatEarnedCredits() {
        let fall = f.semester(2026, .fall), later = f.semester(2029, .fall)
        var first = f.course("세미나", in: fall, "U", credits: 1)
        first.gradingMode = .passFail
        var again = f.course("세미나 재수강", in: later, "S", credits: 1)
        again.gradingMode = .passFail
        again.retakeOf = first.id
        let settled = GPACalculator.settled([first, again], catalog: f.catalog)
        #expect(f.catalog.grade(settled[0].finalGrade)?.symbol == "R")
        #expect(GPACalculator.cumulative(semesters: [fall, later], courses: settled, catalog: f.catalog).totalCredits == 1)
    }

    @Test func theRuleAllowsCZeroOrLowerAndCapsTheRetakeAtBPlus() {
        let rule = RetakeRule()
        let grade = { (s: String) in f.catalog.grade(f.grade(s)) }
        #expect(rule.canRetake(grade("C0")) && rule.canRetake(grade("F")) && rule.canRetake(grade("U")) && rule.canRetake(nil))
        #expect(!rule.canRetake(grade("C+")) && !rule.canRetake(grade("S")))
        #expect(rule.allows(grade("B+")) && rule.allows(grade("S")) && !rule.allows(grade("A0")))

        let fall = f.semester(2026, .fall), later = f.semester(2029, .fall)
        var again = f.course("재수강", in: later, "B+")
        #expect(rule.refusal(retake: again, original: f.course("처음", in: fall, "C0"), catalog: f.catalog) == nil)
        #expect(rule.refusal(retake: again, original: f.course("처음", in: fall, "C+"), catalog: f.catalog) == .originalTooHigh)
        again.finalGrade = f.grade("A0")
        #expect(rule.refusal(retake: again, original: f.course("처음", in: fall, "F"), catalog: f.catalog) == .overCap)
        // 가정 성적도 상한을 넘지 못한다.
        again.finalGrade = nil
        again.expectedGrade = f.grade("A+")
        #expect(rule.refusal(retake: again, original: f.course("처음", in: fall, "F"), catalog: f.catalog) == .overCap)
        again.expectedGrade = nil
        again.gradingMode = .passFail
        #expect(rule.refusal(retake: again, original: f.course("처음", in: fall, "F"), catalog: f.catalog) == .modeDiffers)
        // 규정을 고치면 그 값으로 본다.
        #expect(RetakeRule(eligibleMaxPoints: 2.5, capPoints: 4).canRetake(grade("C+")))
    }

    @Test func theOutlookShowsTheGpaBeforeAndAfterAPlannedRetake() throws {
        let fall = f.semester(2026, .fall)
        var failed = f.course("그래프", in: fall, "F")
        failed.retake = RetakePlan(year: 2029, term: .fall, code: "MM4402")
        var transcript = Transcript(semesters: [fall])
        transcript.retake = RetakeRule()
        let courses = [failed, f.course("선대", in: fall, "A0"), f.course("네트워크", in: fall, "B0")]
        let outlook = try #require(RetakeOutlook.outlooks(courses: courses, transcript: transcript, catalog: f.catalog).first)
        // 재수강 전은 21 / 9다. 재수강 성적을 모르면 상한인 B+로 보아 (21 + 10.5) / 9 = 3.5다.
        #expect(abs((outlook.before.gpa ?? .nan) - 21.0 / 9) < 1e-9)
        #expect(outlook.assumed?.symbol == "B+" && outlook.after.gpa == 3.5 && outlook.refusal == nil)
        #expect(outlook.plan?.code == "MM4402" && outlook.retake == nil)

        // C+는 재수강할 수 없는 성적이라 까닭을 알린다.
        var fine = f.course("확률", in: fall, "C+")
        fine.retake = RetakePlan(year: 2029, term: .fall)
        #expect(RetakeOutlook.outlooks(courses: [fine], transcript: transcript, catalog: f.catalog).first?.refusal == .originalTooHigh)
    }

    @Test func aRetakePlanReadsTheSemesterAndTheSubstituteCode() {
        #expect(RetakePlan("2029-3") == RetakePlan(year: 2029, term: .fall))
        #expect(RetakePlan("2029-3:MM4402") == RetakePlan(year: 2029, term: .fall, code: "MM4402"))
        #expect(RetakePlan("2029") == nil && RetakePlan("2029-9") == nil)
    }

    // 재수강으로 이어진 두 과목은 하나만 평점에 들고, 든 쪽은 평점이 낮지 않은 쪽이다.
    @Test func onlyTheBetterOfARetakePairCounts() async {
        await propertyCheck(input: zip(Gen.int(in: 0...9), Gen.int(in: 0...9), Gen.int(in: 1...4))) { a, b, credits in
            let fall = f.semester(2026, .fall), later = f.semester(2029, .fall)
            var first = f.course("처음", in: fall, credits: Double(credits))
            first.finalGrade = f.catalog.letterGrades[a].id
            var again = f.course("재수강", in: later, credits: Double(credits))
            again.finalGrade = f.catalog.letterGrades[b].id
            again.retakeOf = first.id
            let settled = GPACalculator.settled([first, again], catalog: f.catalog)
            let replaced = settled.filter { $0.finalGrade == LetterGrade.replaced.id }
            #expect(replaced.count == 1)
            let total = GPACalculator.cumulative(semesters: [fall, later], courses: settled, catalog: f.catalog)
            #expect(total.totalCredits <= Double(credits) && total.effectiveCredits <= Double(credits))
            let points = [f.catalog.letterGrades[a].points, f.catalog.letterGrades[b].points].compactMap { $0 }
            if let gpa = total.gpa { #expect(points.contains(gpa)) }
            // 재수강 과목이 든 것은 학점을 받고 평점이 낮지 않을 때뿐이다.
            if replaced.first?.id == first.id {
                #expect(f.catalog.letterGrades[b].earnsCredits)
                #expect((f.catalog.letterGrades[b].points ?? 0) >= (f.catalog.letterGrades[a].points ?? 0))
            }
        }
    }
}
