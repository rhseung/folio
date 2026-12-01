import SwiftUI

// 본문 안의 주 단추다. 보이는 높이는 32pt이고 누르는 자리만 44pt다.
struct CapsuleButtonStyle: ButtonStyle {
    @Environment(\.accent) private var accent
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typeface.caption.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(Theme.Palette.onFill)
            .padding(.horizontal, Theme.Space.l)
            .frame(height: Theme.Space.xxl)
            .background(accent == .gray ? Color.accentColor : accent.fill, in: .capsule)
            .opacity(!isEnabled ? Theme.Opacity.disabled : configuration.isPressed ? Theme.Opacity.ended : 1)
            .contentShape(TouchTarget())
    }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
    static var capsule: Self { .init() }
}
