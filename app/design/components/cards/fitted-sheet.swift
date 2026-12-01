import SwiftUI

struct FittedSheet: ViewModifier {
    var active = true
    // 재기 전의 첫 높이다. 0이면 시트가 접힌 채로 떴다가 펴진다.
    @State private var height: CGFloat = 320
    @State private var homeRoom: CGFloat = 0
    // 시트는 키보드 위에 떠도 홈 막대 자리를 높이에 더하므로, 빼지 않으면 내용과 키보드 사이가 그만큼 빈다.
    var overKeyboard = false

    func body(content: Content) -> some View {
        if active {
            ScrollView {
                content.onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    height = $0
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self) {
                min($0.safeAreaInsets.bottom, Theme.Space.xxl)
            } action: {
                homeRoom = $0
            }
            .presentationDetents([.height(overKeyboard ? height - homeRoom : height)])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.Palette.page)
        } else {
            content
        }
    }
}

extension View {
    func fittedSheet(active: Bool = true, overKeyboard: Bool = false) -> some View {
        modifier(FittedSheet(active: active, overKeyboard: overKeyboard))
    }
}
