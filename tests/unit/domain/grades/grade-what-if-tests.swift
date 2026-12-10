import FolioCore
import FolioDomain
import Foundation
import Testing

struct GradeWhatIfTests {
    let f = GradeFixture()

    @Test func eachGradeGivesItsTermAndCumulativeGpa() throws {
        let spring = f.semester(2026, .spring), fall = f.semester(2026, .fall)
        let target = f.course("그래프", in: fall)
        var guessed = f.course("확률", in: fall)
        guessed.expectedGrade = f.grade("B0")
        let courses = [f.course("미적", in: spring, "A0"), target, f.course("선대", in: fall, "A0"), guessed]
        var transcript = Transcript(semesters: [spring, fall])
        transcript.scholarships = [Scholarship(name: "이공계", minGPA: 3.5, minCredits: 9)]

        let rows = GradeWhatIf.rows(course: target.id, courses: courses, transcript: transcript, catalog: f.catalog)
        #expect(rows.map(\.grade.symbol) == ["A+", "A0", "B+", "B0", "C+", "C0", "D0", "F", "S", "U"])
        // F면 학기는 (0 + 12 + 9) / 9, 누적은 (12 + 21) / 12 = 2.75다. 다른 과목의 가정 성적 B0도 함께 센다.
        let failed = try #require(rows.first { $0.grade.symbol == "F" })
        #expect(abs((failed.semester.gpa ?? .nan) - 21.0 / 9) < 1e-9 && failed.cumulative.gpa == 2.75)
        #expect(abs((failed.percentile ?? .nan) - (55 + 210.0 / 9)) < 1e-9)
        // 받은 학점이 6이라 이수학점도, 평점도 미달이다. F는 재수강할 수 있다.
        #expect(failed.failing.map(\.name) == ["이공계"] && failed.canRetake)
        // B+면 (10.5 + 12 + 9) / 9 = 3.5라 장학금 기준을 채우고, 재수강할 수 있는 성적이 아니다.
        let fine = try #require(rows.first { $0.grade.symbol == "B+" })
        #expect(fine.semester.gpa == 3.5 && fine.failing.isEmpty && !fine.canRetake)
        #expect(rows.first { $0.grade.symbol == "C0" }?.canRetake == true)
        // 재수강 과목은 상한인 B+ 위의 평어를 넣어 보지 않는다.
        var again = f.course("재수강", in: fall)
        again.retakeOf = courses[0].id
        let capped = GradeWhatIf.rows(course: again.id, courses: courses + [again], transcript: transcript, catalog: f.catalog)
        #expect(capped.first?.grade.symbol == "B+" && !capped.contains { $0.grade.symbol == "A0" })
        // 없는 과목은 줄이 없다.
        #expect(GradeWhatIf.rows(course: UUID(), courses: courses, transcript: transcript, catalog: f.catalog).isEmpty)
    }
}
