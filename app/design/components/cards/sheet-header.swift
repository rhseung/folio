import SwiftUI

struct SheetHeader<Leading: View, Trailing: View>: View {
    let title: String
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            Text(title).font(Theme.Typeface.bodyLarge.weight(.semibold)).lineLimit(1)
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
