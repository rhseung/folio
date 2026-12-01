import SwiftUI

struct SheetHeader<Leading: View, Trailing: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            Text(title).font(Theme.Typeface.bodyLarge.weight(.semibold))
            HStack {
                leading
                Spacer()
                trailing
            }
        }
        .frame(minHeight: Theme.Size.phoneButton)
    }
}
