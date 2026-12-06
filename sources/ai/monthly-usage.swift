import FolioDomain
import Foundation

public struct MonthlyUsage: Sendable, Equatable {
    public var year: Int
    public var month: Int
    public var requests: Int
    public var inputTokens: Int
    public var outputTokens: Int
    // 작업마다 쓴 토큰(`Usage.totalTokens`)이다. 설정의 모델 탭이 작업 옆에 이번 달 쓴 토큰을 보인다.
    public var tasks: [ClaudeTask: Int] = [:]

    public var tokens: Int { inputTokens + outputTokens }
}
