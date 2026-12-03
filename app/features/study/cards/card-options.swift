import FolioDomain
import SwiftUI

// 객관식 카드의 보기 목록이다. 노트 옆 칸의 카드와 카드 넘기기 시트가 함께 쓴다. 보기는 글이 길어 TF의 캡슐처럼 한 줄에 나란히 둘 수
// 없으므로 세로로 쌓는다. 답한 뒤에는 정답을 초록 체크로, 틀리게 고른 보기를 빨간 가위표로 남기고 나머지는 흐리게 한다.
struct CardOptions: View {
    enum Size {
        case compact, large
    }

    let card: StudyCard
    // 답한 뒤에만 있다. 고른 보기를 모르는 답(예전 로그)은 nil이고 정답만 표시한다.
    let picked: Int?
    let isAnswered: Bool
    var size = Size.compact
    // 번호 키는 지금 답할 카드 한 장에만 준다.
    var keyed = false
    // 보기마다 흔들린 수다. 값이 1 늘면 그 보기가 한 번 흔들린다. 보기마다 따로 세는 것은, 수 하나를 모든 보기가 나눠 가지면 고르지
    // 않은 보기까지 함께 흔들리고 처음 틀린 보기는 0에서 단번에 뛰어 여러 번 흔들리기 때문이다.
    var shakes: [Int: Int] = [:]
    let choose: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: size == .large ? Theme.Space.s : Theme.Space.xs) {
            ForEach(Array((card.options ?? []).enumerated()), id: \.offset) { i, option in
                row(i, option)
            }
        }
    }

    func row(_ i: Int, _ option: String) -> some View {
        let isAnswer = isAnswered && card.correct == i
        let isMiss = isAnswered && !isAnswer && picked == i
        let tone: Tone? = isAnswer ? .success : isMiss ? .danger : nil
        return Button {
            choose(i)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                // 번호는 키보드의 번호 키와 같다. 키가 없는 기기에서도 보기를 부르는 이름이 된다.
                Text(verbatim: "\(i + 1)").font(Theme.Typeface.label).monospacedDigit()
                    .foregroundStyle(tone?.foreground ?? Theme.Palette.textTertiary)
                StudyText(text: option, look: .card).frame(maxWidth: .infinity, alignment: .leading)
                if isAnswer || isMiss {
                    Image(systemName: isAnswer ? "checkmark" : "xmark").imageScale(.small).accessibilityHidden(true)
                }
            }
            .foregroundStyle(tone?.foreground ?? Theme.Palette.text)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, size == .large ? Theme.Space.m : Theme.Space.s)
            .frame(minHeight: size == .large ? Theme.Size.bigButton : Theme.Size.optionTile)
            .modifier(
                AnswerFeedback(fill: tone?.fill, shakes: shakes[i] ?? 0, shape: .rect(cornerRadius: Theme.Radius.control))
            )
            .contentShape(TouchTarget())
        }
        .buttonStyle(.pointing(.plain))
        // 키를 주지 않을 때는 없는 차례를 넘긴다. 차례가 키 목록 밖이면 키가 붙지 않는다.
        .shortcut(.solveChoice, at: keyed && !isAnswered ? i : -1)
        .allowsHitTesting(!isAnswered)
        .opacity(isAnswered && tone == nil ? Theme.Opacity.disabled : 1)
        .accessibilityAddTraits(isAnswer ? .isSelected : [])
    }
}
