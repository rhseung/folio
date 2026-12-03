import FolioDomain
import SwiftUI

struct CardFlipSheet: View {
    @State private var model: CardFlipModel
    // TF 카드와 객관식 카드에서 고른 단추가 반응하는 동안이다. 이유는 그 반응이 끝난 뒤에 펼친다.
    @State private var settling = false
    @State private var shakes = 0
    @State private var optionShakes: [Int: Int] = [:]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openLink) private var openLink
    @Environment(\.screenRequests) private var requests
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(workspace: Workspace, course: UUID, unit: UUID?, scope: [UUID]? = nil) {
        _model = State(initialValue: CardFlipModel(workspace: workspace, courseId: course, unitId: unit, scope: scope))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(spacing: Theme.Space.m) {
                Text(model.title).font(Theme.Typeface.columnTitle).lineLimit(1)
                Spacer(minLength: Theme.Space.m)
                if !model.isDone, !model.deck.isEmpty {
                    Text(model.progress).font(Theme.Typeface.caption).monospacedDigit().foregroundStyle(Theme.Palette.textTertiary)
                }
                Button(.commonClose) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let card = model.current {
                switch card.kind {
                case .flip:
                    face(card)
                    answers
                case .trueFalse:
                    claim(card)
                    choices(card)
                case .choice:
                    claim(card)
                    CardOptions(
                        card: card, picked: model.option, isAnswered: model.hasPicked, size: .large, keyed: true, shakes: optionShakes
                    ) { i in
                        choose(card, i)
                    }
                    .id(card.id)
                }
                footer
            } else if model.isDone {
                done
            } else {
                EmptyLine(String(localized: .cardsFlipEmpty))
            }
        }
        .padding(Theme.Space.xl)
        .sheetWidth(Theme.Size.solveSetup)
        .background(Theme.Palette.page)
        .font(Theme.Typeface.body)
        .onChange(of: requests.cards, initial: true) { _, show in if let show { model.show(show) } }
    }

    // 면을 누르면 뒤집는다. 스페이스 키도 같다. 다음 카드는 새 판이라 돌지 않고 앞면으로 놓인다.
    func face(_ card: StudyCard) -> some View {
        Button {
            model.flip()
        } label: {
            FlipCard(flipped: model.flipped) {
                side(card.front, hint: true)
            } back: {
                side(card.back, hint: false)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .shortcut(.cardFlip)
        .id(card.id)
    }

    func side(_ text: String, hint: Bool) -> some View {
        VStack(spacing: Theme.Space.m) {
            StudyText(text: text, look: .card).multilineTextAlignment(.center)
            if hint { Text(.cardsFlipHint).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary) }
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.flipCardMin)
        .background(Theme.Palette.card, in: .rect(cornerRadius: Theme.Radius.card))
    }

    // 뒤집기 전에는 틀림과 맞음을 고르지 않는다. 답을 떠올려 본 뒤에 고르게 하기 위해서다.
    var answers: some View {
        HStack(spacing: Theme.Space.m) {
            big(String(localized: .cardsUnknown), tone: .danger, key: .cardUnknown) { model.mark(known: false) }
            big(String(localized: .cardsKnown), tone: .success, key: .cardKnown) { model.mark(known: true) }
        }
        .disabled(!model.flipped)
        .opacity(model.flipped ? 1 : Theme.Opacity.disabled)
    }

    // TF 카드와 객관식 카드는 뒤집을 면이 없다. 문장을 보이고, 답을 고르면 같은 자리에 이유를 펼친다. 무엇이 답인지는 아래의 단추가 보인다.
    func claim(_ card: StudyCard) -> some View {
        VStack(spacing: Theme.Space.m) {
            Caption(card.kind.label)
            StudyText(text: card.front, look: .card).multilineTextAlignment(.center)
            if model.hasPicked, !settling {
                StudyText(text: card.back, look: .card).foregroundStyle(Theme.Palette.textSecondary).multilineTextAlignment(.center)
                    .transition(.opacity)
            }
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.flipCardMin)
        .background(Theme.Palette.card, in: .rect(cornerRadius: Theme.Radius.card))
    }

    // 답한 뒤에는 답을 초록 체크로, 틀리게 고른 쪽을 빨간 가위표로 남긴다.
    func choices(_ card: StudyCard) -> some View {
        HStack(spacing: Theme.Space.m) {
            ForEach([true, false], id: \.self) { value in
                let isAnswer = model.picked != nil && card.answer == value
                let isMiss = model.picked == value && !isAnswer
                big(
                    String(localized: value ? .solveTrue : .solveFalse), systemImage: isAnswer ? "checkmark" : isMiss ? "xmark" : nil,
                    tone: isAnswer ? .success : isMiss ? .danger : .plain,
                    key: model.picked == nil ? (value ? .solveTrue : .solveFalse) : nil,
                    // 카드의 답이 아닌 쪽만 흔들린다.
                    shakes: card.answer == value ? 0 : shakes, settled: model.picked != nil
                ) {
                    pick(card, value)
                }
            }
        }
    }

    // 맞히면 고른 단추가 초록으로 차오르고, 틀리면 빨갛게 차오르며 흔들린다. 그 뒤에 이유를 펼친다.
    func pick(_ card: StudyCard, _ answer: Bool) {
        guard !reduceMotion else { return model.pick(answer) }
        let right = card.knows(picking: answer)
        settling = true
        withAnimation(right ? Theme.Motion.standard : Theme.Motion.shake) {
            model.pick(answer)
            if !right { shakes += 1 }
        } completion: {
            withAnimation(Theme.Motion.standard) { settling = false }
        }
    }

    func choose(_ card: StudyCard, _ option: Int) {
        guard !reduceMotion else { return model.choose(option) }
        let right = card.knows(option: option)
        settling = true
        withAnimation(right ? Theme.Motion.standard : Theme.Motion.shake) {
            model.choose(option)
            if !right { optionShakes[option, default: 0] += 1 }
        } completion: {
            withAnimation(Theme.Motion.standard) { settling = false }
        }
    }

    // 왼쪽은 방금 답을 되돌리는 자리이고, 오른쪽은 답을 본 TF 카드와 객관식 카드에서 다음으로 넘어가는 자리다.
    var footer: some View {
        HStack(spacing: Theme.Space.l) {
            undo
            if model.hasSource {
                // 시트에서는 카드를 누르면 뒤집히므로, 출처로 가는 길은 이 단추다. 노트는 시트 뒤에 열리므로 시트를 닫는다.
                AnswerCapsule(title: String(localized: .noteCardsOpenSection), systemImage: "arrow.up.forward", look: .quiet) {
                    guard let link = model.source else { return }
                    dismiss()
                    openLink(link, in: .beside, course: model.courseId)
                }
            }
            Spacer(minLength: 0)
            if model.hasPicked, !settling {
                Button(.cardsFlipNext) { model.next() }.buttonStyle(.prominent).keyboardShortcut(.defaultAction).controlSize(.large)
                    .transition(.opacity)
            }
        }
        .frame(minHeight: Theme.Size.touchTarget)
    }

    var undo: some View {
        AnswerCapsule(title: String(localized: .cardsUndo), systemImage: "arrow.uturn.backward", look: .quiet) {
            withAnimation(reduceMotion ? nil : Theme.Motion.standard) { model.undo() }
        }
        .disabled(!model.canUndo)
        .opacity(model.canUndo ? 1 : Theme.Opacity.disabled)
    }

    // 답한 뒤의 단추(`settled`)는 결과를 보이는 표시라 누름만 받지 않고, 고르지 않은 쪽만 흐리게 한다.
    func big(
        _ title: String, systemImage: String? = nil, tone: Tone, key: ShortcutID?, shakes: Int = 0, settled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.s) {
                if let systemImage { Image(systemName: systemImage).imageScale(.small).accessibilityHidden(true) }
                Text(title)
            }
            .font(Theme.Typeface.figureMedium)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.bigButton)
            .foregroundStyle(tone.foreground)
            .modifier(
                AnswerFeedback(fill: tone == .plain ? nil : tone.fill, shakes: shakes, shape: .rect(cornerRadius: Theme.Radius.control))
            )
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .shortcut(key)
        .allowsHitTesting(!settled)
        .opacity(settled && tone == .plain ? Theme.Opacity.disabled : 1)
    }

    var done: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text(model.resultLine).font(Theme.Typeface.figureMedium).monospacedDigit()
            HStack(spacing: Theme.Space.m) {
                undo
                Spacer(minLength: 0)
                if !model.unknown.isEmpty { Button(.cardsFlipAgain) { model.againUnknown() } }
                Button(.commonDone) { dismiss() }.buttonStyle(.prominent).keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
    }
}
