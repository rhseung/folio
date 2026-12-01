import SwiftUI

struct RowTitle: View {
    let title: String
    var detail: String?
    @Environment(\.phoneShell) private var phone

    var body: some View {
        if phone {
            VStack(alignment: .leading, spacing: 0) { lines }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) { lines }
        }
    }

    @ViewBuilder private var lines: some View {
        Text(title).font(Theme.Typeface.bodyStrong).lineLimit(1).layoutPriority(1)
        if let detail {
            Text(detail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
        }
    }
}
