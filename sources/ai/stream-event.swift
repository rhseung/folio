import Foundation

public enum StreamEvent: Sendable, Equatable {
    case turn
    case text(String)
    case tool(String)
    case toolInput(String)
    // 이 답이 지금까지 쓴 비용(달러)이다. 요청이 끝날 때마다 보낸다.
    case spent(Double)
}
