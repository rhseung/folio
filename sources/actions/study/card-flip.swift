import FolioDomain
import FolioStorage
import Foundation

@Action(
    "card flip", "카드를 넘겨 보고 알았는지 기록. 모르면 --unknown, TF 카드는 --answer, 객관식 카드는 --pick",
    discussion: """
        TF 카드는 고른 답을 --answer true나 --answer false로 준다. 객관식 카드는 고른 보기의 번호(1부터)를 --pick으로 준다. \
        카드의 답과 같으면 맞음, 다르면 틀림으로 기록한다.
        """, effect: .logs,
    done: "카드 '{card}'을(를) 기록했습니다",
    examples: [
        #"folio card flip EC4207/매칭 "최대 매칭의 정의""#, #"folio card flip EC4207/매칭 "최대 매칭의 정의" --unknown"#,
        #"folio card flip EC4207/매칭 "모든 정규 이분 그래프에는 완전 매칭이 있다" --answer true"#,
        #"folio card flip EC4207/매칭 "완전 매칭이 있을 조건" --pick 2"#,
    ],
    phrases: ["카드 외웠", "카드 몰랐", "참거짓 카드 답", "객관식 카드 답"],
    panel: true)
public struct CardFlip {
    @Arg var course: Course.ID
    /// 단원
    @Arg var unit: FolioDomain.Unit.ID
    /// 카드 ID 또는 앞면 글
    @Arg var card: StudyCard.ID
    /// 몰랐음
    @Off("unknown") var known = true
    /// TF 카드에서 고른 답. true 또는 false
    var answer: Bool?
    /// 객관식 카드에서 고른 보기의 번호. 1부터 센다
    var pick: Int?

    public func run(_ ctx: ActionContext) throws {
        guard let found = try ctx.store(course).loadCards(unit: unit).model.cards.first(where: { $0.id == card }) else {
            throw ActionError.notFound(String(localized: .errorNotFoundItem(String(localized: .valueCard))))
        }
        switch (found.kind, answer, pick) {
        case (.flip, nil, nil): try ctx.log(CardFlipEvent(cardId: card, known: known), course: course)
        case (.trueFalse, let picked?, nil):
            try ctx.log(CardFlipEvent(cardId: card, known: found.knows(picking: picked), answer: picked), course: course)
        case (.choice, nil, let number?):
            let count = found.options?.count ?? 0
            guard (1...max(count, 1)).contains(number), count > 0 else {
                throw ActionError.input(String(localized: .errorCardPickRange(count)))
            }
            try ctx.log(CardFlipEvent(cardId: card, known: found.knows(option: number - 1), pick: number - 1), course: course)
        case (.flip, _, _): throw ActionError.input(String(localized: .errorCardAnswerOnFlip))
        case (.trueFalse, _, _): throw ActionError.input(String(localized: .errorCardAnswerMissing))
        case (.choice, _, _): throw ActionError.input(String(localized: .errorCardPickMissing))
        }
    }
}
