import FolioDomain
import SwiftUI

// 기본 스타일을 감싸므로 `.plain`이나 `.borderless`는 모양을 지킨다. 명시한 `.buttonStyle`은 이 스타일을 대체하므로,
// 루트에 한 번 두고 명시한 `.buttonStyle`마다 다시 감싼다.
struct PointingButtonStyle<Base: PrimitiveButtonStyle>: PrimitiveButtonStyle {
    let base: Base
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(base)
            #if os(macOS)
        .pointerStyle(isEnabled ? .link : nil)
            #else
        // 창의 `.controlSize(.large)`는 Mac의 버튼을 키우려는 값인데, iPad에서는 시스템 버튼이 48pt가 된다. 본문 버튼은 32pt다.
        .controlSize(.small)
            #endif
    }
}
