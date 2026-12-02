import FolioDomain
import SwiftUI

// 기본 스타일을 감싸므로 `.plain`이나 `.borderless`는 모양을 지킨다. 명시한 `.buttonStyle`은 이 스타일을 대체하므로,
// 루트에 한 번 두고 명시한 `.buttonStyle`마다 다시 감싼다.
struct PointingButtonStyle<Base: PrimitiveButtonStyle>: PrimitiveButtonStyle {
    let base: Base
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(base)
            #if os(macOS)
        .pointerStyle(isEnabled ? .link : nil)
            #else
        // iOS의 기본 크기로 그린 테두리 버튼은 본문의 32pt 캡슐보다 크다. 호출부가 키운 버튼(시트의 확인, 첫 실행의 주 버튼)은 그 크기를
        // 둔다. 보이는 캡슐이 작아도 누르는 영역은 44pt다(`docs/design/input.md`).
        .controlSize(controlSize > .regular ? controlSize : .small)
        .contentShape(TouchTarget())
            #endif
    }
}
