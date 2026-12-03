#if os(iOS)
import FolioDomain
import SwiftUI

struct PhoneBar<Center: View, Tools: View>: View {
    let title: String
    let trail: CrumbTrail
    let back: (() -> Void)?
    // 가운데에 다른 것(칸 캡슐)이 서면 제목을 숨긴다. 양 옆에 나란히 두면 제목이 가운데에서 밀려난다.
    var showsTitle = true
    @ViewBuilder let center: Center
    @ViewBuilder let tools: Tools

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            HStack(spacing: 0) {
                if let back {
                    Button(.navigationBack, systemImage: "chevron.backward", action: back).buttonStyle(.glassCircle)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            Group {
                if showsTitle { titleView } else { center.fixedSize() }
            }
            .layoutPriority(1)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                HStack(spacing: 0) { tools }
                    .buttonStyle(.toolbar)
                    .menuStyle(.button)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .fixedSize()
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Theme.Space.l)
        .frame(height: Theme.Size.phoneBar)
        // 시스템의 가장자리 흐림만으로는 막대의 제목과 그 밑을 지나는 글이 겹쳐 읽히지 않는다.
        .background {
            LinearGradient(
                stops: [
                    .init(color: Theme.Palette.page, location: 0),
                    .init(color: Theme.Palette.page.opacity(Theme.Opacity.veil), location: 0.6),
                    .init(color: Theme.Palette.page.opacity(0), location: 1),
                ], startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
        .animation(Theme.Motion.quick, value: trail.headerVisible)
    }

    @ViewBuilder var titleView: some View {
        if let column = trail.column {
            Button(action: column.toggle) {
                HStack(spacing: Theme.Space.xs) {
                    name
                    Image(systemName: "chevron.down").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.textTertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(TouchTarget())
            }
            .buttonStyle(.plain)
        } else if !trail.headerVisible {
            name.transition(.opacity)
        }
    }

    var name: some View {
        Text(title).font(Theme.Typeface.bodyStrong).foregroundStyle(Theme.Palette.text).lineLimit(1).truncationMode(.middle)
    }
}
#endif
