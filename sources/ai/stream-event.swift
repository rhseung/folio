import Foundation

public enum StreamEvent: Sendable, Equatable {
    case turn
    case text(String)
    case tool(String)
    case toolInput(String)
    // 이 답이 지금까지 쓴 토큰(`Usage.freshTokens`)이다. 요청이 끝날 때마다 보낸다.
    case spent(Int)
}
