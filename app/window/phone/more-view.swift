import FolioDomain
import SwiftUI

struct MoreView: View {
    @Environment(\.openLink) private var openLink

    var body: some View {
        Page(maxWidth: 760) {
            PageHeader(title: String(localized: .rootNavMore))
            VStack(spacing: Theme.Space.l) {
                ForEach(AppLink.Kind.morePlaces, id: \.self) { places in
                    Card {
                        ForEach(places, id: \.self) { place in row(place, last: place == places.last) }
                    }
                }
            }
        }
    }

    @ViewBuilder func row(_ kind: AppLink.Kind, last: Bool) -> some View {
        if let place = kind.place {
            Button {
                openLink(.place(kind))
            } label: {
                CardRow(last: last) {
                    LineIcon(symbol: place.symbol).foregroundStyle(Theme.Palette.chromeIcon).frame(width: Theme.Space.xl)
                    Text(place.title).font(Theme.Typeface.bodyStrong)
                    Spacer(minLength: Theme.Space.s)
                    Image(systemName: "chevron.right").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.textTertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pointing(.plain))
        }
    }
}
