import FolioDomain
import SwiftUI

// 처음 읽는 중인 목록 카드다. `CardRow`와 같은 행 높이, 여백, 구분선이라 다 읽은 행이 같은 자리에 들어온다.
struct SkeletonRows: View {
    var count = 4
    var leading = true
    var trailing = true

    // 막대의 폭을 행마다 다르게 해야 글이 든 목록처럼 읽힌다. 같은 폭이 늘어서면 표의 칸처럼 보였다.
    private static let widths: [CGFloat] = [168, 120, 208, 144, 184]

    var body: some View {
        Card {
            ForEach(0..<count, id: \.self) { i in
                CardRow(last: i == count - 1) {
                    if leading {
                        SkeletonTile()
                    }
                    Skeleton(width: Self.widths[i % Self.widths.count])
                    Spacer(minLength: Theme.Space.m)
                    if trailing { Skeleton(width: Theme.Size.numberColumn, font: Theme.Typeface.caption) }
                }
            }
        }
        .skeleton()
    }
}

private struct SkeletonTile: View {
    @Environment(\.skeletonDim) private var dim

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(Theme.Palette.skeleton)
            .frame(width: Theme.Size.tile, height: Theme.Size.tile)
            .opacity(dim ? Theme.Opacity.breathe : 1)
    }
}
