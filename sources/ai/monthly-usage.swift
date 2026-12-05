import FolioDomain
import Foundation

public struct MonthlyUsage: Sendable, Equatable {
    public var year: Int
    public var month: Int
    public var requests: Int
    public var inputTokens: Int
    public var outputTokens: Int
    public var cost: Double
    // 값을 아는 모델의 비용만 작업마다 더한다. 설정의 모델 탭이 작업 옆에 이번 달 쓴 돈을 보인다.
    public var tasks: [ClaudeTask: Double] = [:]
}
