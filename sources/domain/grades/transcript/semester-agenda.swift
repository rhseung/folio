import FolioCore
import Foundation

// 학기에 할 학사 일이다. 재수강하기로 한 과목의 수강신청과, 휴학에서 돌아오는 학기의 장학금 심사다. 저장하지 않고 과목의
// 재수강 계획과 학기 목록에서 계산한다.
public enum SemesterAgenda: Sendable, Equatable, Identifiable {
    // 이 학기에 다시 듣기로 한 과목이다. 대체 과목의 코드가 있으면 그 과목으로 신청한다.
    case retake(course: Course, code: String?)
    // 휴학 뒤 첫 학기에는 휴학 직전 정규학기의 성적으로 장학금을 심사한다.
    case scholarshipReview(Scholarship, graded: Semester)

    // 할 일이 있는 앞으로의 학기 하나다.
    public struct Upcoming: Sendable, Equatable {
        public var year: Int
        public var term: Term
        public var items: [SemesterAgenda]
    }

    public var id: String {
        switch self {
        case .retake(let course, _): "retake-\(course.id)"
        case .scholarshipReview(let scholarship, _): "review-\(scholarship.id)"
        }
    }

    // 화면과 CLI가 함께 쓰는 한 줄이다.
    public var text: String {
        switch self {
        case .retake(let course, let code):
            code.map { String(localized: .agendaRetakeAs(course.title, $0)) } ?? String(localized: .agendaRetake(course.title))
        case .scholarshipReview(let scholarship, let graded): String(localized: .agendaScholarshipReview(scholarship.name, graded.name))
        }
    }

    // `year`와 `term`의 학기에 할 일이다. 아직 학기 목록에 없는 학기도 물을 수 있다.
    public static func items(year: Int, term: Term, courses: [Course], transcript: Transcript) -> [SemesterAgenda] {
        let items: [SemesterAgenda] = courses.filter { $0.retake?.year == year && $0.retake?.term == term }
            .sorted { $0.title < $1.title }.map { .retake(course: $0, code: $0.retake?.code) }
        guard term == .spring || term == .fall else { return items }
        let order = year * 10 + (term.folderNumber ?? 0)
        // 바로 앞 정규학기 자리가 휴학이고 이 학기는 휴학이 아니면 돌아오는 학기다. 앞 자리는 달력으로 정해서, 돌아온 뒤의
        // 학기들이 목록에 아직 없어도 첫 학기만 심사 학기가 된다.
        let before = term == .spring ? (year - 1, Term.fall) : (year, Term.spring)
        let find = { (y: Int, t: Term) in transcript.semesters.first { $0.year == y && $0.term == t } }
        guard find(before.0, before.1)?.isLeave == true, find(year, term)?.isLeave != true,
            let graded = transcript.semesters.filter({ $0.isRegular && $0.order < order }).max(by: { $0.order < $1.order })
        else { return items }
        return items + transcript.scholarships.map { .scholarshipReview($0, graded: graded) }
    }

    // 앞으로 할 일이 있는 학기를 이른 순서로 모은다. 재수강 예정 학기와 휴학 뒤 첫 정규학기다.
    public static func upcoming(courses: [Course], transcript: Transcript, after today: LocalDate) -> [Upcoming] {
        var keys = Set(courses.compactMap { c in c.retake.map { $0.year * 10 + ($0.term.folderNumber ?? 0) } })
        let terms = transcript.semesters.filter { $0.term == .spring || $0.term == .fall }.sorted { $0.order < $1.order }
        for (i, s) in terms.enumerated() where s.isLeave {
            // 휴학이 끝난 다음 정규학기는 목록에 아직 없을 수 있다.
            let next = i + 1 < terms.count ? terms[i + 1] : nil
            if let next, !next.isLeave { keys.insert(next.order) }
            if next == nil { keys.insert(s.term == .spring ? s.year * 10 + 3 : (s.year + 1) * 10 + 1) }
        }
        let current = transcript.semesters.current(on: today)?.order ?? 0
        return keys.filter { $0 >= current }.sorted().compactMap { key in
            guard let term = Term.ordered.first(where: { $0.folderNumber == key % 10 }) else { return nil }
            let items = items(year: key / 10, term: term, courses: courses, transcript: transcript)
            return items.isEmpty ? nil : Upcoming(year: key / 10, term: term, items: items)
        }
    }
}
