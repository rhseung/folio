import FolioDomain
import SwiftUI

struct Page<Content: View, Backdrop: View>: View {
    var maxWidth: CGFloat = Theme.Size.pageMaxWidth
    var anchor: PageAnchor?
    @ViewBuilder var backdrop: Backdrop
    @ViewBuilder var content: Content
    // private으로 두지 않는다. private 속성이 있으면 memberwise init도 private이 된다.
    @Environment(\.linkFocus) var focus
    @Environment(\.pageGutter) var gutter
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.jumpsToAnchor) var jumpsToAnchor
    @Environment(\.phoneShell) var phone

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // LazyVStack을 쓰지 않는다. lazy stack은 애니메이션 중에 페이지 폭이 바뀌면(과목 열이 붙거나 숨을 때)
                // 보이는 블록을 제자리에 두려고 스크롤 위치를 옮기고, 그래서 페이지가 0.25초 동안 위아래로 흔들렸다.
                // 좁은 페이지가 블록을 더 높게 쌓을수록 더 심했다. 페이지에는 블록이 몇 개뿐이고 긴 목록이 없다.
                VStack(alignment: .leading, spacing: phone ? Theme.Space.xl : Theme.Space.section) { content }
                    // 페이드가 숨긴 스크롤 막대 설정은 environment를 통해 안쪽 모든 것에 전달된다. 페이지 위의 텍스트
                    // 영역과 시트가 자기 막대를 지키도록 여기서 되돌린다.
                    .scrollIndicators(.automatic)
                    .frame(maxWidth: maxWidth, alignment: .leading)
                    .padding(.horizontal, gutter)
                    .padding(.top, phone ? Theme.Space.s : Theme.Space.xl)
                    .clearOfColumnButtons(inset: Theme.Space.xl)
                    .padding(.bottom, Theme.Space.xxl * 2)
                    .frame(maxWidth: .infinity)
                    .background(alignment: .top) { if !phone { backdrop } }
                    .pageScrollWithoutBounce()
            }
            .modifier(PageEdges())
            .keyboardDismissal()
            .task(id: focus) {
                guard let focus else { return }
                try? await Task.sleep(for: .milliseconds(100))
                withAnimation(.snappy) { proxy.scrollTo(focus, anchor: UnitPoint(x: 0.5, y: 0.2)) }
            }
            .task(id: anchor) {
                guard let anchor else { return }
                try? await Task.sleep(for: .milliseconds(100))
                // 처음 열 때도 바로 옮기지 않고 미끄러져 간다. 어디서 출발해 어디에 닿았는지 보여야 위아래에 무엇이 있는지 안다.
                withAnimation(reduceMotion || jumpsToAnchor ? nil : Theme.Motion.scroll) { proxy.scrollTo(anchor.id, anchor: .top) }
            }
        }
        .background(Theme.Palette.page)
        .foregroundStyle(Theme.Palette.text)
        .font(Theme.Typeface.body)
    }
}

extension Page where Backdrop == EmptyView {
    init(maxWidth: CGFloat = Theme.Size.pageMaxWidth, anchor: PageAnchor? = nil, @ViewBuilder content: () -> Content) {
        self.init(maxWidth: maxWidth, anchor: anchor, backdrop: { EmptyView() }, content: content)
    }
}

// iPhone의 본문은 떠 있는 막대 밑으로 지나가므로 자르지 않고 시스템의 가장자리 효과로 흐린다.
private struct PageEdges: ViewModifier {
    @Environment(\.phoneShell) private var phone
    @Environment(CrumbTrail.self) private var trail: CrumbTrail?
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        if phone {
            content
                .scrollIndicators(.never)
                .scrollEdgeEffectStyle(.soft, for: .all)
                .onScrollGeometryChange(for: Bool.self) {
                    $0.contentOffset.y + $0.contentInsets.top < Theme.Size.phoneBar
                } action: { _, visible in
                    trail?.setHeader(visible: visible, owner: owner)
                }
                .onAppear { trail?.setHeader(visible: true, owner: owner) }
                .onDisappear { trail?.clearHeader(owner: owner) }
        } else {
            content.overflowFade(.vertical).scrollEdgeEffectHidden(true, for: .top)
        }
    }
}
