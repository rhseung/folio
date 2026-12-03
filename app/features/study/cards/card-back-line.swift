import FolioDomain
import SwiftUI

// 목록에서 카드의 앞면 아래에 적는 줄이다. TF 카드와 객관식 카드는 형식과 답을 이유 앞에 따로 놓는다.
struct CardBackLine: View {
    let card: StudyCard
    var lineLimit = 1

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            if card.kind == .trueFalse, let answer = card.answer {
                Text(card.kind.label).fontWeight(.semibold)
                Text(answer ? .solveTrue : .solveFalse).foregroundStyle(Theme.Palette.textSecondary)
            }
            if card.kind == .choice, let option = card.correctOption {
                Text(card.kind.label).fontWeight(.semibold)
                StudyText(text: option, look: .prose).lineLimit(1).foregroundStyle(Theme.Palette.textSecondary)
            }
            StudyText(text: card.back, look: .prose).lineLimit(lineLimit)
        }
        .font(Theme.Typeface.caption)
        .foregroundStyle(Theme.Palette.textTertiary)
    }
}
