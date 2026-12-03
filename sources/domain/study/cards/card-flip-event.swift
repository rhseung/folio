import FolioCore
import Foundation

public struct CardFlipEvent: LogEvent, Equatable {
    public static let type = "card_flip"
    // 이 줄의 로그 ID다. 무른 줄(`CardUnflipEvent`)이 이 값으로 넘긴 줄을 가리킨다. 모든 로그 줄이 이미 ID를 가지므로 줄 안에 다시
    // 쓰지 않고, 저장소가 읽을 때 채운다. 그래서 무르기가 생기기 전에 쓴 줄도 무를 수 있다.
    public var id: UUID?
    public var cardId: UUID
    public var known: Bool
    // 참·거짓 카드에서 고른 답이다. 다른 카드를 넘긴 줄에는 없다.
    public var answer: Bool?
    // 객관식 카드에서 고른 보기의 차례다. 틀린 카드를 다시 열 때 어느 보기를 골랐는지 보이려고 남긴다.
    public var pick: Int?

    private enum CodingKeys: String, CodingKey {
        case cardId, known, answer, pick
    }

    public init(id: UUID? = nil, cardId: UUID, known: Bool, answer: Bool? = nil, pick: Int? = nil) {
        self.id = id
        self.cardId = cardId
        self.known = known
        self.answer = answer
        self.pick = pick
    }
}
