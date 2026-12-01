import FolioCore
import Foundation

// 잘못 누른 답을 무른다. 로그는 줄을 고치거나 지우지 않으므로 무르기도 줄을 더하고, 세는 쪽(`CardFlips`)이 무른 줄을 뺀다.
// 넘긴 줄에 표시를 더하지 않고 종류를 따로 둔 것은, 이 종류를 모르는 예전 앱이 무른 줄을 넘긴 줄로 한 번 더 세지 않게 하기 위해서다.
public struct CardUnflipEvent: LogEvent, Equatable {
    public static let type = "card_unflip"
    public var cardId: UUID
    // 무르는 넘긴 줄의 로그 ID다. 차례가 아니라 ID로 가리켜야, 다른 기기가 그사이 같은 카드를 넘겼어도 누른 그 답이 물러진다.
    public var flipId: UUID

    public init(cardId: UUID, flipId: UUID) {
        self.cardId = cardId
        self.flipId = flipId
    }
}
