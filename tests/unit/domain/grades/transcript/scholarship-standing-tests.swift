import FolioCore
import FolioDomain
import Foundation
import Testing

struct ScholarshipStandingTests {
    let f = GradeFixture()
    // 평점 3.5나 백분위 87 가운데 하나와 12학점을 채워야 하고, 두 번 미달하면 자격을 잃는다.
    let scholarship = Scholarship(name: "이공계", minGPA: 3.5, minPercentile: 87, minCredits: 12, maxFailures: 2)

    func standing(_ semesters: [Semester], _ courses: [Course]) -> ScholarshipStanding? {
        ScholarshipStanding.standings(
            [scholarship], semesters: semesters, courses: courses, catalog: f.catalog, percentile: PercentileRule()
        ).first
    }

    func term(_ semester: Semester, _ grades: [String?]) -> [Course] {
        grades.enumerated().map { f.course("과목 \($0.offset)", in: semester, $0.element) }
    }

    @Test func aTermPassesByGpaOrByPercentileAndNeedsTheCredits() throws {
        let fall = f.semester(2026, .fall)
        // (12 + 10.5 + 9 + 9 + 7.5) / 15 = 3.2라 평점은 못 미치지만 백분위가 55 + 32 = 87이다.
        let edge = try #require(standing([fall], term(fall, ["A0", "B+", "B0", "B0", "C+"]))?.terms.first)
        #expect(abs((edge.summary.gpa ?? .nan) - 3.2) < 1e-9 && abs((edge.percentile ?? .nan) - 87) < 1e-9 && edge.passes)
        // F가 하나면 (12 × 3 + 9 + 0) / 15 = 3.0, 백분위 85라 미달이다. 받은 학점은 12라 이수학점은 채운다.
        let failed = try #require(standing([fall], term(fall, ["A0", "A0", "A0", "B0", "F"]))?.terms.first)
        #expect(failed.summary.gpa == 3 && failed.shortfalls == [.grade])
        // 네 과목에서 F가 하나면 받은 학점이 9라 이수학점도 미달이다. (12 × 3) / 12 = 3.0이다.
        let short = try #require(standing([fall], term(fall, ["A0", "A0", "A0", "F"]))?.terms.first)
        #expect(short.shortfalls == [.grade, .credits])
    }

    @Test func failuresAreCountedOverRegularTermsOnly() throws {
        let spring = f.semester(2026, .spring), summer = f.semester(2026, .summer), fall = f.semester(2026, .fall)
        let away = f.semester(2027, .spring, leave: "군휴학")
        let courses =
            term(spring, ["B0", "B0", "B0", "B0"]) + term(summer, ["F"]) + term(fall, ["A0", "A0", "A0", "A0"])
        let one = try #require(standing([spring, summer, fall, away], courses))
        // 계절학기와 휴학 학기는 심사하지 않는다.
        #expect(one.terms.map(\.semester.id) == [spring.id, fall.id])
        #expect(one.failures == 1 && !one.isLost)
        let next = f.semester(2029, .spring)
        let two = try #require(standing([spring, fall, next], courses + term(next, ["B0", "B0", "B0", "B0"])))
        #expect(two.failures == 2 && two.isLost)
    }

    @Test func aTermWithOpenGradesIsJudgedByExpectedGrades() throws {
        let fall = f.semester(2026, .fall)
        var courses = term(fall, ["A0", "A0", "A0", "B0", nil])
        // 가정 성적이 없으면 나온 성적만으로 예상한다. (36 + 9) / 12 = 3.75다.
        let open = try #require(standing([fall], courses)?.terms.first)
        #expect(open.expected && open.summary.gpa == 3.75 && open.passes)
        // 남은 과목을 F로 가정하면 3.0이라 미달이고, 확정 미달로 세지는 않는다.
        courses[4].expectedGrade = f.grade("F")
        let assumed = try #require(standing([fall], courses))
        #expect(assumed.terms.first?.shortfalls == [.grade] && assumed.failures == 0 && assumed.expectedFailures == 1)
        // 성적이 하나도 없는 학기는 심사하지 않는다.
        #expect(standing([fall], term(fall, [nil, nil]))?.terms.isEmpty == true)
    }

    // 2026 봄에 D0 하나를 포함해 12학점을 받아 이수학점을 채웠다. 뒤에 그 과목을 재수강해도 지난 학기의 심사는 그대로다.
    @Test func aLaterRetakeDoesNotChangeATermAlreadyJudged() throws {
        let spring = f.semester(2026, .spring), later = f.semester(2027, .fall)
        var courses = term(spring, ["A0", "A0", "A0", "D0"])
        var again = f.course("재수강", in: later, "B0")
        again.retakeOf = courses[3].id
        courses += [again] + term(later, ["A0", "A0", "A0"])
        let standing = try #require(standing([spring, later], courses))
        let first = try #require(standing.terms.first)
        // (12 × 3 + 3) / 12 = 3.25, 백분위 87.5라 통과였고 받은 학점도 12 그대로다.
        #expect(first.summary.totalCredits == 12 && first.summary.gpa == 3.25 && first.passes)
        // 재수강 학기에는 재수강 성적이 든다. (9 + 12 × 3) / 12 = 3.75다.
        #expect(standing.terms.last?.summary.gpa == 3.75 && standing.failures == 0)
    }

    @Test func theReturnTermIsJudgedByTheLastRegularTermBeforeTheLeave() {
        let fall = f.semester(2026, .fall)
        let away = [f.semester(2027, .spring, leave: "군휴학"), f.semester(2027, .fall, leave: "군휴학")]
        let back = f.semester(2028, .spring)
        #expect(ScholarshipStanding.reviewed(before: back, in: [fall] + away + [back])?.id == fall.id)
    }
}
