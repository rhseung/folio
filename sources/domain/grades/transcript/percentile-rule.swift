import Foundation

// 평점을 백분위로 바꾸는 식이다. 학교마다 달라 `transcript.json`에 두고, 기본값은 GIST의 `55 + 평점 × 10`이다.
public struct PercentileRule: Codable, Sendable, Equatable {
    public var base: Double
    public var perPoint: Double

    public static let defaultBase = 55.0
    public static let defaultPerPoint = 10.0

    public init(base: Double = defaultBase, perPoint: Double = defaultPerPoint) {
        self.base = base
        self.perPoint = perPoint
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        base = try c.decodeIfPresent(Double.self, forKey: .base) ?? Self.defaultBase
        perPoint = try c.decodeIfPresent(Double.self, forKey: .perPoint) ?? Self.defaultPerPoint
    }

    public func percentile(gpa: Double) -> Double { base + gpa * perPoint }

    public static func label(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "-" }
}
