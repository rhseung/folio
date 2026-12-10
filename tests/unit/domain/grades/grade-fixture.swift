import FolioCore
import FolioDomain
import Foundation

// 재수강, 장학금, 성적 시나리오 검사가 함께 쓰는 평어표와 학기다. 성적은 모두 지어낸 것이다.
struct GradeFixture {
    let device = UUID()
    let now = Date(timeIntervalSince1970: 0)

    let catalog: Catalog = {
        func grade(_ symbol: String, _ points: Double?, credits: Bool = true) -> LetterGrade {
            LetterGrade(
                device: UUID(), at: Date(timeIntervalSince1970: 0), symbol: symbol, points: points, countsInGpa: points != nil,
                countsInCredits: credits)
        }
        return Catalog(letterGrades: [
            grade("A+", 4.5), grade("A0", 4), grade("B+", 3.5), grade("B0", 3), grade("C+", 2.5), grade("C0", 2), grade("D0", 1),
            grade("F", 0, credits: false), grade("S", nil), grade("U", nil, credits: false),
        ])
    }()

    func grade(_ symbol: String) -> UUID {
        guard let grade = catalog.letterGrades.first(where: { $0.symbol == symbol }) else { preconditionFailure("평어 \(symbol)") }
        return grade.id
    }

    func semester(_ year: Int, _ term: Term, leave: String? = nil) -> Semester {
        var s = Semester(device: device, at: now, year: year, term: term)
        s.leave = leave
        return s
    }

    func course(_ title: String, in semester: Semester, _ symbol: String? = nil, credits: Double = 3) -> Course {
        var c = Course(device: device, at: now, semesterId: semester.id, title: title, credits: credits)
        c.finalGrade = symbol.map(grade)
        return c
    }
}
