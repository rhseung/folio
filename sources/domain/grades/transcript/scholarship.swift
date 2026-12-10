import FolioCore
import Foundation

// 받는 장학금과 그 유지 조건이다. 정규학기마다 평점이나 백분위 가운데 하나와 이수학점을 채워야 한다.
public struct Scholarship: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    // 둘 다 적으면 하나만 채워도 된다. 둘 다 없으면 이수학점만 본다.
    public var minGPA: Double?
    public var minPercentile: Double?
    public var minCredits: Double
    // 미달이 이 횟수에 이르면 자격을 잃는다. nil이면 세기만 한다.
    public var maxFailures: Int?
    public var memo: String

    public init(
        id: UUID = NewID.make("scholarship"), name: String, minGPA: Double? = nil, minPercentile: Double? = nil, minCredits: Double = 0,
        maxFailures: Int? = nil, memo: String = ""
    ) {
        self.id = id
        self.name = name
        self.minGPA = minGPA
        self.minPercentile = minPercentile
        self.minCredits = minCredits
        self.maxFailures = maxFailures
        self.memo = memo
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        minGPA = try c.decodeIfPresent(Double.self, forKey: .minGPA)
        minPercentile = try c.decodeIfPresent(Double.self, forKey: .minPercentile)
        minCredits = try c.decodeIfPresent(Double.self, forKey: .minCredits) ?? 0
        maxFailures = try c.decodeIfPresent(Int.self, forKey: .maxFailures)
        memo = try c.decodeIfPresent(String.self, forKey: .memo) ?? ""
    }

    public enum Shortfall: Sendable, Equatable {
        case grade, credits
    }

    // 한 학기의 성적이 채우지 못한 조건이다. 비어 있으면 통과다. 이수학점은 학점을 받은 과목만 센다.
    public func shortfalls(_ summary: GPACalculator.Summary, percentile rule: PercentileRule) -> [Shortfall] {
        var out: [Shortfall] = []
        if minGPA != nil || minPercentile != nil {
            let gpa = summary.gpa
            // 평점 3.2의 백분위는 87이지만 나눗셈의 끝자리 때문에 86.999…로 나올 수 있어, 기준에 꼭 맞는 값은 채운 것으로 본다.
            let slack = 1e-9
            let byGPA = minGPA.map { min in gpa.map { $0 >= min - slack } ?? false } ?? false
            let byPercentile = minPercentile.map { min in gpa.map { rule.percentile(gpa: $0) >= min - slack } ?? false } ?? false
            if !byGPA && !byPercentile { out.append(.grade) }
        }
        if summary.totalCredits < minCredits { out.append(.credits) }
        return out
    }
}
