import SwiftUI

struct GlassCircleButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let filled = prominent && isEnabled
        configuration.label
            .labelStyle(.iconOnly)
            .font(Theme.Glyph.toolbar)
            .foregroundStyle(filled ? Theme.Palette.onFill : isEnabled ? Theme.Palette.chromeIcon : Theme.Palette.textTertiary)
            .frame(width: Theme.Size.phoneButton, height: Theme.Size.phoneButton)
            .contentShape(TouchTarget())
            .glassEffect(.regular.tint(filled ? Color.accentColor : nil).interactive(isEnabled), in: .circle)
    }
}

extension ButtonStyle where Self == GlassCircleButtonStyle {
    static var glassCircle: Self { .init() }
    static var glassCircleProminent: Self { .init(prominent: true) }
}
