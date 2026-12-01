import SwiftUI

// 시트 안에서 한 줄이 동작 하나인 행이다.
struct ActionRow: View {
    let title: String
    let symbol: String
    var last = false
    var role: ButtonRole?
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(role: role, action: action) {
            CardRow(last: last) {
                LineIcon(symbol: symbol)
                Text(title).font(Theme.Typeface.bodyStrong).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(role == .destructive ? Theme.Palette.danger : Theme.Palette.text)
            .opacity(isEnabled ? 1 : Theme.Opacity.disabled)
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
    }
}
