import FolioDomain
import SwiftUI

struct PageBar<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @Environment(\.columnButtons) private var columnButtons
    @Environment(\.phoneShell) private var phone

    var body: some View {
        let afterButtons = Theme.Space.s + CGFloat(columnButtons) * (Theme.Size.toolbarButton + Theme.Space.s)
        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.xxs) {
                leading
                Spacer(minLength: Theme.Space.s)
                trailing
            }
            .lineLimit(1)
            .buttonStyle(.toolbar)
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .padding(.leading, columnButtons > 0 ? afterButtons : Theme.Space.m)
            .padding(.trailing, Theme.Space.m)
            .padding(.vertical, columnButtons > 0 ? Theme.Space.s : Theme.Space.xs)
            // iPhone의 막대는 본문 위에 떠 있으므로 경계선 대신 본문이 막대 아래로 지나간다.
            if !phone { Theme.Palette.lineSoft.frame(height: 1) }
        }
    }
}
