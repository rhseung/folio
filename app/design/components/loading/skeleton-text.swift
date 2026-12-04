import FolioDomain
import SwiftUI

// 처음 읽는 중인 글이다(노트 본문, 텍스트 파일, 받아쓰기). 제목 한 줄 아래 문단을 두고, 문단의 끝 줄은 짧게 끊는다.
struct SkeletonText: View {
    var paragraphs = 3
    var title = true

    private static let ends: [CGFloat] = [240, 160, 288]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            if title { Skeleton(width: Theme.Size.textField, font: Theme.Typeface.columnTitle) }
            ForEach(0..<paragraphs, id: \.self) { p in
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    ForEach(0..<3, id: \.self) { _ in Skeleton(font: Theme.Typeface.bodyLarge) }
                    Skeleton(width: Self.ends[p % Self.ends.count], font: Theme.Typeface.bodyLarge)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .skeleton()
    }
}
