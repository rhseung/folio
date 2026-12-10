import Foundation

// 재수강으로 이어진 두 과목 가운데 평점에 드는 쪽을 정한다. 재수강해서 학점을 받으면 처음 성적은 R이 되고 재수강 학기의 평점에
// 든다. 재수강 성적이 더 낮으면 처음 성적으로 계산하고 재수강 성적은 들지 않는다.
public enum RetakeStanding: Sendable, Equatable {
    // 다른 학기의 성적으로 계산해 이 과목의 성적은 평점과 학점에 들지 않는다.
    case replaced(by: UUID)

    // 과목마다의 처지다. 표에 없는 과목은 제 성적 그대로 든다. 재수강 과목에 성적이 아직 없으면 아무것도 바뀌지 않는다.
    public static func standings(of courses: [Course], catalog: Catalog) -> [UUID: RetakeStanding] {
        var result: [UUID: RetakeStanding] = [:]
        let byId = Dictionary(courses.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for retake in courses {
            guard let originalId = retake.retakeOf, let original = byId[originalId], let grade = catalog.grade(retake.finalGrade) else {
                continue
            }
            let before = catalog.grade(original.finalGrade)
            // 평점이 없는 성적(S/U)끼리는 학점을 받은 쪽이 이긴다.
            let better = grade.earnsCredits && (grade.points ?? 0) >= (before?.points ?? 0)
            if better {
                result[original.id] = .replaced(by: retake.id)
            } else if before != nil {
                result[retake.id] = .replaced(by: original.id)
            }
        }
        return result
    }
}

extension LetterGrade {
    // 재수강으로 다른 학기의 성적이 대신 드는 과목의 성적이다. 평어표에 없어도 읽히고, 평점과 학점에 들지 않는다. 계산할 때만
    // 쓰고 파일에 쓰지 않는다.
    public static let replaced: LetterGrade = {
        // 고정한 값이라 실패하지 않는다.
        let id = UUID(uuidString: "00000000-0000-4000-8000-00000000000A") ?? UUID()
        var grade = LetterGrade(
            id: id, device: id, at: Date(timeIntervalSince1970: 0), symbol: "R", points: nil, countsInGpa: false,
            countsInCredits: false)
        grade.countsTowardGraduation = false
        return grade
    }()
}

extension GPACalculator {
    // 평점을 셀 과목 목록이다. `expected`면 성적이 아직 없는 과목에 가정 성적을 넣고, 재수강으로 밀려난 성적은 R로 바꾼다.
    // 학기, 누적, 전공, 졸업 요건이 모두 이 목록으로 계산해야 같은 과목을 두 번 세지 않는다.
    public static func settled(_ courses: [Course], catalog: Catalog, expected: Bool = false) -> [Course] {
        var courses = courses
        if expected {
            for i in courses.indices where courses[i].finalGrade == nil { courses[i].finalGrade = courses[i].expectedGrade }
        }
        let standings = RetakeStanding.standings(of: courses, catalog: catalog)
        for i in courses.indices where standings[courses[i].id] != nil { courses[i].finalGrade = LetterGrade.replaced.id }
        return courses
    }
}
