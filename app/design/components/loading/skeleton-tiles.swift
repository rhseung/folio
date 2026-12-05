import FolioDomain
import SwiftUI

// 처음 읽는 중인 카드 격자다. 받은 최소 폭과 높이로 실제 카드와 같은 격자를 만들고, 카드 안에는 종류, 제목, 미리보기 두세 줄,
// 날짜의 자리를 둔다.
struct SkeletonTiles: View {
    var count = 8
    let minimum: CGFloat
    let height: CGFloat
    var compact = false

    private static let titles: [CGFloat] = [120, 96, 136, 108]

    var body: some View {
        let padding = compact ? Theme.Space.m : Theme.Space.l
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minimum), spacing: Theme.Space.m, alignment: .top)], alignment: .leading,
            spacing: Theme.Space.m
        ) {
            ForEach(0..<count, id: \.self) { i in
                Card(padding: padding) {
                    VStack(alignment: .leading, spacing: compact ? Theme.Space.tight : Theme.Space.s) {
                        Skeleton(width: Theme.Size.numberColumn, font: Theme.Typeface.caption)
                        Skeleton(
                            width: Self.titles[i % Self.titles.count],
                            font: compact ? Theme.Typeface.bodyStrong : Theme.Typeface.bodyLarge)
                        ForEach(0..<(compact ? 1 : 2), id: \.self) { _ in Skeleton(font: Theme.Typeface.caption) }
                        Skeleton(width: Theme.Size.dateTimeColumn, font: Theme.Typeface.caption)
                        Spacer(minLength: 0)
                        Skeleton(width: Theme.Size.ddayColumn, font: Theme.Typeface.caption)
                    }
                    .frame(maxWidth: .infinity, minHeight: height - padding * 2, alignment: .topLeading)
                }
            }
        }
        .skeleton()
    }
}
