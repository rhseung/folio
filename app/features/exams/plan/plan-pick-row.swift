import SwiftUI

struct PlanPickRow: View {
    let title: String
    let detail: String
    let isOn: Bool
    let last: Bool
    let toggle: () -> Void
    @Environment(\.accent) private var accent

    var body: some View {
        Button(action: toggle) {
            CardRow(last: last) {
                LineIcon(symbol: isOn ? "checkmark.circle" : "circle", filled: isOn)
                    .foregroundStyle(isOn ? accent.color : Theme.Palette.textTertiary).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(title).lineLimit(1)
                    Text(detail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
