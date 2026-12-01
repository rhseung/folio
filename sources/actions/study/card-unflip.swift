import FolioDomain
import FolioStorage
import Foundation

@Action(
    "card unflip", "카드에 잘못 남긴 답 되돌리기. 오늘 넘긴 가장 최근 답 하나만 되돌린다",
    discussion: "넘긴 기록은 지우지 않고 되돌린 줄을 더한다. 카드의 상태, 넘긴 수, 계획의 정독 진행은 되돌린 답을 빼고 센다. 되돌린 뒤에는 card flip으로 다시 답한다.",
    effect: .logs, done: "카드 '{card}'의 답을 되돌렸습니다", examples: [#"folio card unflip EC4207/매칭 "최대 매칭의 정의""#],
    phrases: ["카드 잘못 눌렀", "카드 답 되돌리기", "카드 답 취소"])
public struct CardUnflip {
    @Arg var course: Course.ID
    /// 단원
    @Arg var unit: FolioDomain.Unit.ID
    /// 카드 ID 또는 앞면 글
    @Arg var card: StudyCard.ID

    public func run(_ ctx: ActionContext) throws {
        guard try ctx.store(course).loadCards(unit: unit).model.cards.contains(where: { $0.id == card }) else {
            throw ActionError.notFound(String(localized: .errorNotFoundItem(String(localized: .valueCard))))
        }
        guard let flip = try ctx.study(course).cards[card]?.undoableFlip else {
            throw ActionError.rule(String(localized: .errorCardNothingToUndo))
        }
        try ctx.log(CardUnflipEvent(cardId: card, flipId: flip), course: course)
    }
}
