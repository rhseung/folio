import FolioDomain
import SwiftUI

// 읽는 중인 글 한 줄의 자리다. 같은 글꼴의 빈 글자로 줄 높이를 잡아, 다 읽은 뒤 글이 들어와도 행의 높이가 바뀌지 않는다.
struct Skeleton: View {
    var width: CGFloat?
    var font = Theme.Typeface.body
    @Environment(\.skeletonDim) private var dim

    var body: some View {
        Text(verbatim: " ")  // strings: data, 줄 높이를 재는 빈 글자다
            .font(font).hidden()
            .frame(width: width).frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.small).fill(Theme.Palette.skeleton).padding(.vertical, Theme.Space.xxs)
                    .opacity(dim ? Theme.Opacity.breathe : 1)
            }
    }
}

extension EnvironmentValues {
    // 숨쉬는 것은 막대뿐이다. 묶음 전체의 투명도를 바꾸면 막대를 담은 카드의 면과 테두리까지 옅어져 종이 위에 뜬 카드처럼 보였다.
    @Entry var skeletonDim = false
}

// 스켈레톤 한 묶음에 한 번 건다. 묶음 안의 막대가 함께 숨쉬고, `loadingDelay` 안에 끝난 읽기에서는 나타나지 않는다.
// 손쉬운 사용의 동작 줄이기에서는 숨쉬지 않고, VoiceOver는 막대를 하나씩 읽지 않고 "불러오는 중"만 읽는다.
extension View {
    func skeleton() -> some View { modifier(SkeletonBreath()) }
}

private struct SkeletonBreath: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var dim = false

    func body(content: Content) -> some View {
        content
            .environment(\.skeletonDim, dim)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(.commonLoading))
            .task {
                guard (try? await Task.sleep(for: Theme.Motion.loadingDelay)) != nil else { return }
                withAnimation(Theme.Motion.quick) { shown = true }
                guard !reduceMotion else { return }
                withAnimation(Theme.Motion.breathe) { dim = true }
            }
    }
}
