import FolioDomain
import SwiftUI

// 노트 옆 카드 칸에 쌓이는 카드 한 장이다. 자리에서 답한다. 기본 카드는 뒤집은 뒤 틀림과 맞음을 고르고, TF 카드는 참이나 거짓을
// 고르면 이유가 펼쳐진다. 무엇이 답이고 무엇을 골랐는지는 답 단추가 보이므로 판정을 글이나 칩으로 다시 적지 않는다.
struct NoteCardTile: View {
    let model: NoteCardsModel
    let record: CourseStudy.CardRecord
    // 키는 지금 답할 카드 한 장의 단추에만 준다. 쌓인 카드가 모두 같은 키를 들으면 어느 카드가 답하는지 알 수 없다.
    let isCurrent: Bool
    // TF 카드에서 고른 단추가 반응하는 동안이다. 이유는 그 반응이 끝난 뒤에 펼친다.
    @State private var settling = false
    @State private var shakes = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openLink) private var openLink

    var body: some View {
        let card = record.card
        let face = model.face(of: card)
        Group {
            switch card.kind {
            case .flip:
                FlipCard(flipped: face != .front) {
                    tile(card) {
                        AnswerCapsule(title: String(localized: .noteCardsFlip), key: isCurrent && face == .front ? .cardFlip : nil) {
                            model.reveal(card)
                        }
                    }
                } back: {
                    tile(card) {
                        Theme.Palette.lineSoft.frame(height: 1)
                        StudyText(text: card.back, look: .card).foregroundStyle(Theme.Palette.textSecondary)
                    } answers: {
                        grades(card, face)
                    }
                }
            case .trueFalse:
                tile(card) {
                    if face.isAnswered, !settling {
                        StudyText(text: card.back, look: .card).foregroundStyle(Theme.Palette.textSecondary).transition(.opacity)
                    }
                } answers: {
                    choice(true, card, face)
                    choice(false, card, face)
                }
            }
        }
        .contextMenu { CardMenu(courseId: model.courseId, card: card) }
    }

    func tile(_ card: StudyCard, @ViewBuilder answers: () -> some View) -> some View {
        tile(card, more: { EmptyView() }, answers: answers)
    }

    // 답하는 줄의 왼쪽 끝은 되돌리기의 자리다. 답한 카드에만 보인다.
    func tile(_ card: StudyCard, @ViewBuilder more: () -> some View, @ViewBuilder answers: () -> some View) -> some View {
        Card(padding: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(alignment: .top, spacing: Theme.Space.s) {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        // 기본 카드에는 형식을 적지 않는다.
                        if card.kind == .trueFalse { Caption(card.kind.label) }
                        StudyText(text: card.front, look: .card)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PageMenuButton { CardMenu(courseId: model.courseId, card: card) }
                }
                more()
                HStack(spacing: Theme.Space.s) {
                    if model.face(of: card).isAnswered {
                        AnswerCapsule(title: String(localized: .cardsUndo), systemImage: "arrow.uturn.backward", look: .quiet) {
                            undo(card)
                        }
                        .disabled(!model.canUndo(record))
                        .transition(.opacity)
                    }
                    Spacer(minLength: 0)
                    answers()
                }
            }
        }
        // 카드의 몸을 누르면 옆 칸의 노트가 이 카드의 출처로 간다. 답 단추와 메뉴는 제 누름을 먼저 받는다. 누르지 않고 찾는 길은
        // 카드 메뉴의 "노트에서 보기"다.
        .opens { openSource(card) }
        .accessibilityAction(named: Text(.noteCardsOpenSection)) { openSource(card) }
    }

    func openSource(_ card: StudyCard) {
        if let link = model.source(of: card) { openLink(link, in: .beside, course: model.courseId) }
    }

    // 뒤집은 면의 틀림과 맞음이다. 답한 뒤에는 고른 쪽만 색으로 남긴다.
    @ViewBuilder func grades(_ card: StudyCard, _ face: NoteCardsModel.Face) -> some View {
        let known: Bool? = if case .answered(let known, _) = face { known } else { nil }
        let keyed = isCurrent && face == .back
        AnswerCapsule(
            title: String(localized: .cardsUnknown), look: known == true ? .plain : .no, key: keyed ? .cardUnknown : nil,
            settled: known != nil
        ) {
            mark(card, known: false)
        }
        AnswerCapsule(
            title: String(localized: .cardsKnown), look: known == false ? .plain : .yes, key: keyed ? .cardKnown : nil,
            settled: known != nil
        ) {
            mark(card, known: true)
        }
    }

    // 답한 뒤에는 답을 초록 체크로, 틀리게 고른 쪽을 빨간 가위표로 보인다.
    func choice(_ value: Bool, _ card: StudyCard, _ face: NoteCardsModel.Face) -> some View {
        let picked: Bool? = if case .answered(_, let picked) = face { picked } else { nil }
        let isAnswer = face.isAnswered && card.answer == value
        let isMiss = face.isAnswered && !isAnswer && picked == value
        return AnswerCapsule(
            title: String(localized: value ? .solveTrue : .solveFalse), systemImage: isAnswer ? "checkmark" : isMiss ? "xmark" : nil,
            look: isAnswer ? .yes : isMiss ? .no : .plain, key: isCurrent && !face.isAnswered ? (value ? .solveTrue : .solveFalse) : nil,
            // 카드의 답이 아닌 쪽만 흔들린다. 틀리게 고른 동안에만 값을 주면, 되돌린 뒤 다시 틀릴 때 0에서 2로 뛰어 두 번 흔들린다.
            shakes: card.answer == value ? 0 : shakes, settled: face.isAnswered
        ) {
            pick(card, value)
        }
    }

    // MARK: Answering

    func mark(_ card: StudyCard, known: Bool) {
        withAnimation(reduceMotion ? nil : Theme.Motion.standard) { model.mark(card, known: known) }
    }

    // 맞히면 고른 단추가 초록으로 차오르고, 틀리면 빨갛게 차오르며 흔들린다. 그 뒤에 이유를 펼친다.
    func pick(_ card: StudyCard, _ answer: Bool) {
        guard !reduceMotion else { return model.pick(card, answer: answer) }
        let right = card.knows(picking: answer)
        settling = true
        withAnimation(right ? Theme.Motion.standard : Theme.Motion.shake) {
            model.pick(card, answer: answer)
            if !right { shakes += 1 }
        } completion: {
            withAnimation(Theme.Motion.standard) { settling = false }
        }
    }

    func undo(_ card: StudyCard) {
        withAnimation(reduceMotion ? nil : Theme.Motion.standard) { model.undo(card) }
    }
}
