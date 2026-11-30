import SwiftUI

// 답 단추의 바탕이다. 고른 답의 색은 왼쪽에서 차오르고, 틀린 답은 짧게 좌우로 흔들린다. 노트 옆 칸의 캡슐과 카드 넘기기 시트의 큰
// 단추가 함께 쓴다. 움직임은 상태를 바꾸는 쪽의 `withAnimation`이 정하므로, 움직임 줄이기를 켠 기기에서는 바로 바뀐다.
struct AnswerFeedback<Outline: Shape>: ViewModifier {
    // 고른 답의 색이다. 고르지 않은 단추는 nil이다.
    let fill: Color?
    // 고르지 않은 단추의 회색 바탕이다. 답이 아닌 조용한 단추(되돌리기)는 바탕 없이 글자만 둔다.
    var plate = true
    // 1 늘 때마다 한 번 흔들린다.
    var shakes = 0
    let shape: Outline

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Theme.Palette.fill.opacity(fill == nil && plate ? 1 : 0)
                    (fill ?? .clear).scaleEffect(x: fill == nil ? 0 : 1, anchor: .leading)
                }
                .clipShape(shape)
            }
            .modifier(Shake(count: CGFloat(shakes)))
    }
}

private struct Shake: GeometryEffect {
    var count: CGFloat
    var animatableData: CGFloat {
        get { count }
        set { count = newValue }
    }

    // 세 번 오가며 끝으로 갈수록 잦아든다. 정수에서는 늘 제자리다.
    func effectValue(size: CGSize) -> ProjectionTransform {
        let t = count - count.rounded(.down)
        return ProjectionTransform(CGAffineTransform(translationX: Theme.Space.tight * sin(t * .pi * 6) * (1 - t), y: 0))
    }
}
