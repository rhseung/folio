import SwiftUI

struct SheetHeader<Leading: View, Trailing: View>: View {
    let title: String
    var mark: CourseMark?
    var step: String?
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack(spacing: Theme.Space.s) {
                    if let mark { mark }
                    Text(title).font(Theme.Typeface.bodyLarge.weight(.semibold)).lineLimit(1)
                }
                if let step {
                    Text(step).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).monospacedDigit()
                }
            }
            .padding(.horizontal, Theme.Size.phoneButton + Theme.Space.s)
            HStack {
                leading
                Spacer()
                trailing
            }
        }
        .frame(minHeight: Theme.Size.phoneButton)
    }
}
