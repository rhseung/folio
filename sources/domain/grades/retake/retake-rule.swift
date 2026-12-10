import Foundation

// 재수강 규정이다. 학교마다 다르므로 `transcript.json`에 두고, 기본값은 GIST 학사편람(2026, 13쪽)이다. C0 이하나 U만 다시 들을
// 수 있고, 다시 받은 성적은 B+를 넘지 못한다.
public struct RetakeRule: Codable, Sendable, Equatable {
    // 이 평점 이하의 성적만 재수강할 수 있다. 평점이 없는 성적은 학점을 주지 않는 것(U)만 된다.
    public var eligibleMaxPoints: Double
    // 재수강 성적이 넘을 수 없는 평점이다.
    public var capPoints: Double

    public static let defaultEligibleMaxPoints = 2.0
    public static let defaultCapPoints = 3.5

    public init(eligibleMaxPoints: Double = defaultEligibleMaxPoints, capPoints: Double = defaultCapPoints) {
        self.eligibleMaxPoints = eligibleMaxPoints
        self.capPoints = capPoints
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        eligibleMaxPoints = try c.decodeIfPresent(Double.self, forKey: .eligibleMaxPoints) ?? Self.defaultEligibleMaxPoints
        capPoints = try c.decodeIfPresent(Double.self, forKey: .capPoints) ?? Self.defaultCapPoints
    }

    public enum Refusal: Sendable, Equatable {
        // 처음 성적이 재수강할 수 있는 성적보다 높다.
        case originalTooHigh
        // 재수강 성적이 상한을 넘는다.
        case overCap
        // 처음과 성적 표기 방식(등급제, S/U)이 다르다.
        case modeDiffers
    }

    // 아직 성적이 없는 과목은 나중에 낮은 성적이 나올 수 있으므로 재수강 예정으로 둘 수 있다.
    public func canRetake(_ grade: LetterGrade?) -> Bool {
        guard let grade else { return true }
        return grade.points.map { $0 <= eligibleMaxPoints } ?? !grade.earnsCredits
    }

    public func allows(_ grade: LetterGrade?) -> Bool { grade?.points.map { $0 <= capPoints } ?? true }

    // 재수강 과목 `retake`가 처음 과목 `original`에 이어질 수 없는 까닭이다. 어긋난 것이 없으면 nil이다.
    public func refusal(retake: Course, original: Course, catalog: Catalog) -> Refusal? {
        if retake.gradingMode != original.gradingMode { return .modeDiffers }
        if !canRetake(catalog.grade(original.finalGrade)) { return .originalTooHigh }
        if !allows(catalog.grade(retake.finalGrade)) || !allows(catalog.grade(retake.expectedGrade)) { return .overCap }
        return nil
    }
}

extension Catalog {
    // 과목에 줄 수 있는 평어다. 재수강 과목은 상한을 넘는 평어를 내놓지 않아, 성적을 고르는 곳이 저장하기 전에 막는다.
    public func grades(for course: Course, retake rule: RetakeRule) -> [LetterGrade] {
        let all = grades(for: course.gradingMode)
        return course.retakeOf == nil ? all : all.filter(rule.allows)
    }
}
