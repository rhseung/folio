import SwiftUI

struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.textTertiary)
            .accessibilityHidden(true)
    }
}
