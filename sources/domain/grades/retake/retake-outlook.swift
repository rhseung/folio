import Foundation

// 재수강 예정이거나 재수강으로 이어진 과목 하나의 전망이다. 성적 화면이 "재수강 전"과 "재수강 후 예상" 평점을 함께 보인다.
public struct RetakeOutlook: Sendable, Equatable, Identifiable {
    public var original: Course
    // 재수강으로 듣는 과목이다. 아직 과목을 만들지 않았으면 nil이다.
    public var retake: Course?
    public var plan: RetakePlan?
    // 재수강 과목 없이 처음 성적으로 센 누적 평점이다.
    public var before: GPACalculator.Summary
    // 처음 성적이 R이 되고 재수강 성적이 든 누적 평점이다. 재수강 성적을 모르면 규정의 상한 성적을 받는다고 본다.
    public var after: GPACalculator.Summary
    // `after`에 넣은 재수강 성적이다.
    public var assumed: LetterGrade?
    public var refusal: RetakeRule.Refusal?
    public var id: UUID { original.id }

    public static func outlooks(courses: [Course], transcript: Transcript, catalog: Catalog) -> [RetakeOutlook] {
        let semesters = transcript.semesters
        let retakes = Dictionary(courses.compactMap { c in c.retakeOf.map { ($0, c) } }, uniquingKeysWith: { a, _ in a })
        return courses.filter { $0.retake != nil || retakes[$0.id] != nil }.map { original in
            let retake = retakes[original.id]
            let best = catalog.grades(for: original.gradingMode).first { transcript.retake.allows($0) && $0.earnsCredits }
            let assumed = catalog.grade(retake?.finalGrade) ?? catalog.grade(retake?.expectedGrade) ?? best
            let alone = courses.filter { $0.id != retake?.id }
            let before = GPACalculator.cumulative(
                semesters: semesters, courses: GPACalculator.settled(alone, catalog: catalog), catalog: catalog)
            var tried = courses
            if let retake {
                for i in tried.indices where tried[i].id == retake.id && tried[i].finalGrade == nil { tried[i].finalGrade = assumed?.id }
            } else if let assumed {
                // 아직 만들지 않은 재수강 과목은 처음 과목의 학점과 분류를 그대로 가진 과목으로 넣어 본다.
                var ghost = original
                ghost.id = UUID()
                ghost.retakeOf = original.id
                ghost.retake = nil
                ghost.finalGrade = assumed.id
                tried.append(ghost)
            }
            let after = GPACalculator.cumulative(
                semesters: semesters, courses: GPACalculator.settled(tried, catalog: catalog), catalog: catalog)
            return RetakeOutlook(
                original: original, retake: retake, plan: original.retake, before: before, after: after, assumed: assumed,
                refusal: retake.flatMap { transcript.retake.refusal(retake: $0, original: original, catalog: catalog) }
                    ?? (transcript.retake.canRetake(catalog.grade(original.finalGrade)) ? nil : .originalTooHigh))
        }
        .sorted { $0.original.title < $1.original.title }
    }
}
