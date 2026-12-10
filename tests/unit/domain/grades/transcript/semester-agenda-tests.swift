import FolioCore
import FolioDomain
import Foundation
import Testing

struct SemesterAgendaTests {
    let f = GradeFixture()

    @Test func theReturnTermHoldsTheScholarshipReviewAndThePlannedTermHoldsTheRetake() throws {
        let fall = f.semester(2026, .fall)
        let away = [(2027, Term.spring), (2027, .fall), (2028, .spring), (2028, .fall)].map { f.semester($0.0, $0.1, leave: "군휴학") }
        var failed = f.course("그래프", in: fall, "F")
        failed.retake = RetakePlan(year: 2029, term: .fall, code: "MM4402")
        var transcript = Transcript(semesters: [fall] + away)
        transcript.scholarships = [Scholarship(name: "이공계", minGPA: 3.5)]

        // 2029 봄은 학기 목록에 아직 없어도 휴학 뒤 첫 학기라 장학금을 심사한다. 심사하는 성적은 휴학 직전인 2026 가을이다.
        let back = SemesterAgenda.items(year: 2029, term: .spring, courses: [failed], transcript: transcript)
        #expect(back == [.scholarshipReview(transcript.scholarships[0], graded: fall)])
        let retaking = SemesterAgenda.items(year: 2029, term: .fall, courses: [failed], transcript: transcript)
        #expect(retaking == [.retake(course: failed, code: "MM4402")])
        // 휴학 중인 학기와 계절학기에는 할 일이 없다.
        #expect(SemesterAgenda.items(year: 2028, term: .spring, courses: [failed], transcript: transcript).isEmpty)
        #expect(SemesterAgenda.items(year: 2029, term: .summer, courses: [failed], transcript: transcript).isEmpty)

        let today = try #require(LocalDate(year: 2026, month: 12, day: 10))
        let upcoming = SemesterAgenda.upcoming(courses: [failed], transcript: transcript, after: today)
        #expect(upcoming.map { "\($0.year)-\($0.term.rawValue)" } == ["2029-spring", "2029-fall"])
    }

    @Test func leaveTermsWithoutDatesAreNotTheCurrentTerm() throws {
        var fall = f.semester(2026, .fall)
        fall.start = LocalDate(year: 2026, month: 9, day: 1)
        fall.end = LocalDate(year: 2026, month: 12, day: 18)
        let away = f.semester(2028, .fall, leave: "군휴학")
        let today = try #require(LocalDate(year: 2026, month: 12, day: 10))
        #expect([fall, away].current(on: today)?.id == fall.id)
        #expect(!away.isRegular && fall.isRegular && !f.semester(2026, .summer).isRegular)
    }
}
