import SwiftUI

// iPad에는 앱 아이콘을 읽는 API가 없고 `.icon` 파일은 빌드할 때에야 아이콘이 되므로, 아이콘을 읽지 않고 직접 그린다.
struct AppMark: View {
    var side: CGFloat = Theme.Size.appMark

    var body: some View {
        // 아이콘 격자는 폭 1024다. 종이는 (360, 232)에서 시작해 오른쪽과 아래 가장자리에서 잘린다. 고리는 x 272에서
        // 시작하는 176×64 캡슐이고 가운데가 y 384, 544, 704, 864에 놓인다. 그라데이션은 고리 넷에 걸쳐 하나로 이어진다.
        let unit = side / 1024
        // 시스템 아이콘의 모서리는 한 변의 약 22%를 반지름으로 하는 continuous 둥근 사각형이다.
        let outline = RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Theme.Palette.markFieldTop, Theme.Palette.markFieldBottom], startPoint: .top, endPoint: .bottom)
            RoundedRectangle(cornerRadius: 72 * unit, style: .continuous)  // design: one-off, the icon's own proportions
                .fill(page)
                .frame(width: 900 * unit, height: 1000 * unit)  // design: one-off, the icon's own proportions
                .offset(x: 360 * unit, y: 232 * unit)  // design: one-off, the icon's own proportions
            LinearGradient(
                colors: [Theme.Palette.markRingTop, Theme.Palette.markRingBottom], startPoint: .top, endPoint: .bottom
            )
            .mask {
                VStack(spacing: 96 * unit) {  // design: one-off, the icon's own proportions
                    ForEach(0..<4, id: \.self) { _ in Capsule() }
                }
            }
            .frame(width: 176 * unit, height: 544 * unit)  // design: one-off, the icon's own proportions
            .offset(x: 272 * unit, y: 352 * unit)  // design: one-off, the icon's own proportions
        }
        .frame(width: side, height: side)
        .clipShape(outline)
        .overlay(outline.strokeBorder(Theme.Palette.lineSoft))
        .accessibilityHidden(true)
    }

    // Icon Composer는 그라데이션의 시작점과 끝점을 종이 전체(900×1000)가 아니라 아이콘 안에 보이는 부분(664×792)에서 잰다.
    // icon.json의 (0.3, 0.2)와 (1, 1)을 종이 전체의 좌표로 바꿔 적는다.
    private var page: LinearGradient {
        LinearGradient(
            colors: [Theme.Palette.markPageTop, Theme.Palette.markPageBottom],
            startPoint: UnitPoint(x: 0.3 * 664 / 900, y: 0.2 * 792 / 1000), endPoint: UnitPoint(x: 664.0 / 900, y: 792.0 / 1000))
    }
}
