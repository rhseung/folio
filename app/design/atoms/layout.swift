import FolioDomain
import SwiftUI

extension EnvironmentValues {
    @Entry var pageGutter: CGFloat = Theme.Space.xxl
}

extension EnvironmentValues {
    // 좁은 창의 탭 막대 틀 안이다. 위 막대가 뒤로, 제목, 도구를 맡아 화면은 열 단추와 빠른 추가 칸을 두지 않는다.
    @Entry var phoneShell = false
    // 떠 있는 막대 밑까지 그리는 UIKit 스크롤 뷰가 내용을 내려 둘 높이다. SwiftUI가 안전 영역을 넘겨주지 않아서 직접 준다.
    @Entry var obscuredTop: CGFloat = 0
    // iPhone 틀이 읽는 화면에 주는 막대 접기다. nil이면 접지 않는다.
    @Entry var foldBars: (@MainActor (Bool) -> Void)?
    @Entry var barsFolded = false
}

extension EnvironmentValues {
    @Entry var revealsOverflow = false
}

// 화면 밖에서 그림을 그릴 때 켠다. `Page`가 앵커로 미끄러져 가지 않고 바로 옮긴다. 시스템의 동작 줄이기 값은 바꿀 수 없다.
extension EnvironmentValues {
    @Entry var jumpsToAnchor = false
}

extension FocusedValues {
    @Entry var outlineCommand: OutlineCommand?
}

extension View {
    func crumb(_ title: String, level: Int, symbol: String? = nil, isFile: Bool = false) -> some View {
        modifier(CrumbStep(title: title, level: level, symbol: symbol, isFile: isFile))
    }
}

private struct CrumbStep: ViewModifier {
    let title: String
    let level: Int
    let symbol: String?
    let isFile: Bool
    @Environment(CrumbTrail.self) private var trail: CrumbTrail?
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear(perform: register)
            .onChange(of: title) { register() }
            .onChange(of: symbol) { register() }
            .onDisappear { trail?.clear(level: level, owner: owner) }
    }

    func register() {
        trail?.set(Crumb(title: title, symbol: symbol, isFile: isFile), level: level, owner: owner)
    }
}

extension View {
    func paperList() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.Palette.page)
            .font(Theme.Typeface.body)
    }

    func floatingGlass() -> some View { modifier(FloatingGlass()) }

    func surface(_ color: Color, in shape: some Shape) -> some View { modifier(Surface(color: color, shape: shape)) }

    func pill(width: CGFloat? = 80, alignment: TextAlignment = .trailing) -> some View {
        textFieldStyle(.plain)
            .multilineTextAlignment(alignment)
            .monospacedDigit()
            .modifier(PillSurface(width: width))
    }

}

extension EnvironmentValues {
    @Entry var onGlass = false
    // iPhone의 폼 행에서는 값을 알약 없이 둔다. 알약의 여백까지 더하면 값이 길 때 이름 아래로 밀린다.
    @Entry var flatControls = false
}

private struct PillSurface: ViewModifier {
    let width: CGFloat?
    @Environment(\.flatControls) private var flat

    func body(content: Content) -> some View {
        if flat {
            content.frame(maxWidth: width, minHeight: Theme.Size.tile).fixedSize(horizontal: false, vertical: true)
        } else {
            content.padding(Theme.Inset.control).frame(width: width).background(Theme.Palette.fill, in: .capsule)
        }
    }
}

private struct Surface<S: Shape>: ViewModifier {
    let color: Color
    let shape: S
    @Environment(\.onGlass) private var onGlass

    func body(content: Content) -> some View {
        content.background(onGlass ? Theme.Palette.text.opacity(Theme.Opacity.wash) : color, in: shape)
    }
}

// 유리에는 `.shadow`를 덧씌우지 않는다. 그림자를 두른 유리는 창이 비활성일 때(다른 앱으로 가서 창이 스테이지 매니저의 옆 줄로
// 밀려났을 때) 어두운 회색으로 그려지고, 글자색은 그대로라 내용을 읽을 수 없다. 유리는 제 그림자를 가진다.
private struct FloatingGlass: ViewModifier {
    @Environment(\.onGlass) private var onGlass

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.floating)
        if onGlass {
            content
                .background(Theme.Palette.text.opacity(Theme.Opacity.wash), in: shape)
                .overlay { shape.strokeBorder(Theme.Palette.text.opacity(Theme.Opacity.edge)) }
        } else {
            content.glassEffect(.regular, in: shape)
        }
    }
}

extension View {
    // 스크롤 막대 대신, 그 너머에 내용이 더 있을 때만 가장자리를 흐린다. mask는 잘라 내기도 하는데, Mac 뷰는 원래 잘라
    // 내지 않는다(사이드바의 학기가 창 버튼 위로 보였다).
    func overflowFade(_ axis: Axis) -> some View { modifier(OverflowFade(axis: axis)) }
}

private struct OverflowFade: ViewModifier {
    let axis: Axis
    @State private var edges = Edge.Set()

    func body(content: Content) -> some View {
        let vertical = axis == .vertical
        let (start, end): (Edge.Set, Edge.Set) = vertical ? (.top, .bottom) : (.leading, .trailing)
        return
            content
            // `.hidden`을 쓰지 않는다. 스크롤 막대를 늘 보이도록 설정하면 `.hidden`도 행 아래에 막대 높이를 남겼다.
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: Edge.Set.self) { g in
                let (offset, visible, size) =
                    vertical
                    ? (g.visibleRect.minY, g.visibleRect.maxY, g.contentSize.height)
                    : (g.visibleRect.minX, g.visibleRect.maxX, g.contentSize.width)
                var past = Edge.Set()
                if offset > 1 { past.insert(start) }
                if visible < size - 1 { past.insert(end) }
                return past
            } action: { _, past in
                withAnimation(Theme.Motion.quick) { edges = past }
            }
            .mask { OverflowFadeMask(axis: axis, edges: edges) }
    }
}

// Claude 패널의 web view는 페이지 안에서 자기 스크롤 영역을 같은 길이로 흐린다(note.css의 `.edge-fade`).
private struct OverflowFadeMask: View {
    let axis: Axis
    let edges: Edge.Set

    var body: some View {
        let vertical = axis == .vertical
        let (start, end): (Edge.Set, Edge.Set) = vertical ? (.top, .bottom) : (.leading, .trailing)
        let (from, to): (UnitPoint, UnitPoint) = vertical ? (.top, .bottom) : (.leading, .trailing)
        let stack = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        stack {
            LinearGradient(colors: [edges.contains(start) ? .clear : .primary, .primary], startPoint: from, endPoint: to)
                .frame(width: vertical ? nil : Theme.Space.xl, height: vertical ? Theme.Space.xl : nil)
            Rectangle()
            LinearGradient(colors: [.primary, edges.contains(end) ? .clear : .primary], startPoint: from, endPoint: to)
                .frame(width: vertical ? nil : Theme.Space.xl, height: vertical ? Theme.Space.xl : nil)
        }
    }
}
