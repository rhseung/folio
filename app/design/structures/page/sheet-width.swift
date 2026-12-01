import SwiftUI

// 창의 시트는 고정 폭이고, iPhone의 시트는 화면의 폭을 따른다.
struct SheetWidth: ViewModifier {
    @Environment(\.phoneShell) private var phone
    let width: CGFloat
    var height: CGFloat?

    func body(content: Content) -> some View {
        if phone {
            content.frame(maxWidth: .infinity).presentationBackground(Theme.Palette.page)
        } else {
            content.frame(width: width, height: height)
        }
    }
}

extension View {
    func sheetWidth(_ width: CGFloat, height: CGFloat? = nil) -> some View {
        modifier(SheetWidth(width: width, height: height))
    }
}
