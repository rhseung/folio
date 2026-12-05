import Foundation

// 한 답에 쓸 비용의 상한이다. 도구 반복은 요청마다 앞의 대화를 모두 다시 보내므로, 도구를 많이 부르는 답은 한 번에
// 몇 달러를 쓸 수 있다. 상한을 넘으면 다음 요청을 보내기 전에 `extend`로 더 쓸지 묻고, 더 쓰면 상한을 같은 폭만큼 올린다.
public struct AnswerBudget: Sendable {
    public var cap: Double
    public let extend: @Sendable (_ spent: Double) async -> Bool

    public init(cap: Double, extend: @escaping @Sendable (_ spent: Double) async -> Bool) {
        self.cap = cap
        self.extend = extend
    }
}
