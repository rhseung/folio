import FolioDomain
import SwiftUI

// 카드에 답하는 단추다. 노트 옆 칸에 쌓인 카드마다 놓이므로 작은 캡슐로 두고, 누르는 자리만 터치 표적만큼 넓힌다.
struct AnswerCapsule: View {
    // `quiet`은 답이 아닌 단추(되돌리기)다. 바탕 없이 흐린 글자로 두어 답 단추와 겨루지 않게 한다.
    enum Look {
        case plain, yes, no, quiet
    }

    let title: String
    var systemImage: String?
    var look = Look.plain
    var key: ShortcutID?
    var shakes = 0
    // 답한 뒤의 단추는 누르는 것이 아니라 결과를 보이는 표시다. 꺼진 단추로 두면 시스템이 고른 답의 색까지 흐리게 하므로, 누름만
    // 받지 않게 하고 고르지 않은 쪽만 흐리게 한다.
    var settled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.xs) {
                if let systemImage { Image(systemName: systemImage).imageScale(.small).accessibilityHidden(true) }
                Text(title)
            }
            .font(Theme.Typeface.bodyStrong)
            .foregroundStyle(ink)
            .lineLimit(1)
            // 바탕이 없는 단추는 글자가 카드의 글과 같은 자리에서 시작한다.
            .padding(.horizontal, look == .quiet ? 0 : Theme.Space.m)
            .frame(minWidth: Theme.Size.touchTarget, minHeight: Theme.Size.answerCapsule)
            .modifier(AnswerFeedback(fill: fill, plate: look != .quiet, shakes: shakes, shape: .capsule))
            .contentShape(TouchTarget())
        }
        .buttonStyle(.pointing(.plain))
        .shortcut(key)
        .allowsHitTesting(!settled)
        .opacity(settled && look == .plain ? Theme.Opacity.disabled : 1)
    }

    var ink: Color {
        switch look {
        case .plain: Theme.Palette.text
        case .quiet: Theme.Palette.textSecondary
        case .yes: Tone.success.foreground
        case .no: Tone.danger.foreground
        }
    }

    var fill: Color? {
        switch look {
        case .plain, .quiet: nil
        case .yes: Tone.success.fill
        case .no: Tone.danger.fill
        }
    }
}
