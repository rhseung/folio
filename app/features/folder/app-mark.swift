import SwiftUI

// iPad에는 앱 아이콘을 읽는 API가 없고 `.icon` 파일은 빌드할 때에야 아이콘이 되므로, 아이콘을 읽지 않고 직접 그린다.
struct AppMark: View {
    var side: CGFloat = Theme.Size.appMark

    var body: some View {
        // 아이콘 격자는 폭 1024다. 종이는 (360, 232)에서 시작해 오른쪽과 아래 가장자리에서 잘린다. 고리는 x 272에서
        // 시작하는 176×64 캡슐이고 가운데가 y 384, 544, 704, 864에 놓인다.
        let unit = side / 1024
        // 시스템 아이콘의 모서리는 한 변의 약 22%를 반지름으로 하는 continuous 둥근 사각형이다.
        let outline = RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Theme.Palette.markFieldTop, Theme.Palette.markFieldBottom], startPoint: .top, endPoint: .bottom)
            RoundedRectangle(cornerRadius: 72 * unit, style: .continuous)  // design: one-off, the icon's own proportions
                .fill(Theme.Palette.markPage)
                .frame(width: 900 * unit, height: 1000 * unit)  // design: one-off, the icon's own proportions
                .offset(x: 360 * unit, y: 232 * unit)  // design: one-off, the icon's own proportions
            ForEach([384, 544, 704, 864], id: \.self) { (center: CGFloat) in  // design: one-off, the icon's own proportions
                Capsule()
                    .fill(Theme.Palette.markRing)
                    .frame(width: 176 * unit, height: 64 * unit)  // design: one-off, the icon's own proportions
                    .offset(x: 272 * unit, y: (center - 32) * unit)  // design: one-off, the icon's own proportions
            }
        }
        .frame(width: side, height: side)
        .clipShape(outline)
        .overlay(outline.strokeBorder(Theme.Palette.lineSoft))
        .accessibilityHidden(true)
    }
}
