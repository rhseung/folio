import SwiftUI

// 큰 제목이 곧 고르기다. iPhone에서 열 대신 쓴다.
struct TitleMenu<Items: View>: View {
    let title: String
    @ViewBuilder var items: Items

    var body: some View {
        Menu {
            items
        } label: {
            HStack(spacing: Theme.Space.s) {
                Text(title).font(Theme.Typeface.pageTitle).foregroundStyle(Theme.Palette.text).lineLimit(1)
                Image(systemName: "chevron.down").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.textTertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(TouchTarget())
        }
        .buttonStyle(.plain)
    }
}
