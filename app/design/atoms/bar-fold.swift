import SwiftUI

// 막대를 자리에서 빼지 않고 화면 밖으로 밀어낸다. 안전 영역이 그대로여야 막대 밑을 지나는 본문이 접고 펼 때 움직이지 않는다.
struct BarFold: ViewModifier {
    let folded: Bool
    // 막대의 아래 끝이 화면 위에서 떨어진 거리다. 이만큼 올려야 막대와 그 위의 배경까지 화면 밖으로 나간다.
    @State private var bottom: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).maxY
            } action: {
                bottom = $0
            }
            .offset(y: folded ? -bottom : 0)
            .allowsHitTesting(!folded)
            .accessibilityHidden(folded)
    }
}

extension View {
    func folded(_ folded: Bool) -> some View { modifier(BarFold(folded: folded)) }
}
