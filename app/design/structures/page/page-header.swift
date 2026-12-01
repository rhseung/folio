import FolioDomain
import SwiftUI

struct PageHeader<Chips: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var chips: Chips
    @Environment(\.phoneShell) var phone
    @Environment(\.pageSection) var section

    var body: some View {
        VStack(alignment: .leading, spacing: phone ? Theme.Space.xs : Theme.Space.s) {
            if phone {
                if let section, !section.eyebrow.isEmpty {
                    Text(section.eyebrow).font(Theme.Typeface.caption.weight(.semibold)).foregroundStyle(section.tint)
                }
                if Chips.self != EmptyView.self { HStack(spacing: Theme.Space.tight) { chips } }
            } else {
                HStack(spacing: Theme.Space.tight) { chips }
            }
            Text(phone ? section?.title ?? title : title).font(Theme.Typeface.pageTitle).lineLimit(phone ? 2 : 1)
            if let subtitle { Text(subtitle).foregroundStyle(Theme.Palette.textTertiary) }
            if phone, let section, section.pages.count > 1 {
                SegmentedControl(selection: section.selection, options: section.pages, fills: true).padding(.top, Theme.Space.m)
            }
        }
    }
}

extension PageHeader where Chips == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}
