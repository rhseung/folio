import SwiftUI

// 앞면과 뒷면을 세로축으로 뒤집어 보인다. 면은 판이 옆을 향하는 순간에 바뀐다. 움직임 줄이기를 켠 기기에서는 돌지 않고 바로 바뀐다.
struct FlipCard<Front: View, Back: View>: View {
    let flipped: Bool
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FlipFaces(turn: flipped ? 1 : 0, front: front, back: back)
            .animation(reduceMotion ? nil : Theme.Motion.flip, value: flipped)
    }
}

// 뷰는 main actor에 묶여 있어서 `Animatable`을 손으로 따르면 격리가 어긋난다. 매크로가 돈 만큼(`turn`)만 보간하게 한다.
@Animatable
private struct FlipFaces<Front: View, Back: View>: View {
    // 0이 앞면이고 1이 뒷면이다.
    var turn: Double
    @AnimatableIgnored var front: Front
    @AnimatableIgnored var back: Back

    var body: some View {
        let showsBack = turn >= 0.5
        FlipHeight(turn: turn) {
            front.opacity(showsBack ? 0 : 1).allowsHitTesting(!showsBack).accessibilityHidden(showsBack)
            back.opacity(showsBack ? 1 : 0).allowsHitTesting(showsBack).accessibilityHidden(!showsBack)
        }
        // 뒷면은 반 바퀴를 마저 도는 대신 반대쪽 옆에서 돌아 들어온다. 보이는 모습은 같고, 멈춘 면에 회전이 남지 않아 뒷면의 글과
        // 단추가 거울상이 되지 않는다.
        .rotation3DEffect(.degrees((showsBack ? turn - 1 : turn) * 180), axis: (x: 0, y: 1, z: 0), perspective: Self.perspective)
    }

    // 폭이 넓은 카드는 기본 원근(1)에서 가까운 쪽 변이 크게 벌어진다.
    static var perspective: CGFloat { 0.4 }
}

// 두 면을 같은 자리에 겹쳐 놓고, 높이는 돈 만큼 앞면의 높이에서 뒷면의 높이로 옮긴다. 보이는 면의 높이만 쓰면 쌓인 카드가 뒤집는
// 중간에 한 번에 밀린다.
private struct FlipHeight: Layout {
    var turn: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        guard let front = sizes.first, let back = sizes.last else { return .zero }
        let turned = min(max(turn, 0), 1)
        return CGSize(width: max(front.width, back.width), height: front.height + (back.height - front.height) * turned)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    // 기본 구현은 물을 때마다 모든 면을 다시 배치한다.
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    )
        -> CGFloat?
    { nil }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
        -> CGFloat?
    { nil }
}
