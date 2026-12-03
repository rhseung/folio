#if os(iOS)
import FolioDomain
import SwiftUI

struct PhonePage<Tools: View>: View {
    let workspace: Workspace
    let panes: TabPanes
    let front: Bool
    let openLink: (Navigator) -> OpenLinkAction
    let play: (UUID, (@MainActor () -> Void)?) -> Void
    let openRecording: () -> Void
    @ViewBuilder let tools: Tools
    @State private var claude = false
    @State private var folded = false
    @State private var folds = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var navigator: Navigator { panes.focused }

    // VoiceOver의 세 손가락 스크롤로는 막대를 다시 펼 방법이 없으므로 접지 않는다.
    var fold: (@MainActor (Bool) -> Void)? {
        guard !voiceOver else { return nil }
        return { folding in
            guard folding != folded else { return }
            withAnimation(Theme.Motion.standard) { folded = folding }
        }
    }

    // 강의실을 고르면 기록에 남지만 LMS 탭의 첫 화면은 그대로이므로 뒤로를 두지 않는다.
    var back: (() -> Void)? {
        guard navigator.history.canGoBack, PhoneTab.root(of: navigator.screen) == nil else { return nil }
        return { navigator.back() }
    }

    var title: String { workspace.paneMark(of: navigator.current, trail: panes.focusedTrail).title }

    var body: some View {
        PaneRow(workspace: workspace, panes: panes, openLink: openLink, play: play, claudeShown: $claude)
            .environment(\.tabFront, front)
            .environment(\.phoneShell, true)
            .environment(\.pageGutter, Theme.Space.l)
            .environment(\.foldBars, fold)
            .environment(\.barsFolded, folded)
            .safeAreaBar(edge: .top, spacing: 0) {
                PhoneBar(title: title, trail: panes.focusedTrail, back: back, showsTitle: panes.count < 2) {
                    PhonePaneSwitcher(workspace: workspace, panes: panes)
                } tools: {
                    // 위 막대의 오른쪽은 늘 "…" 하나다. 도구를 나란히 두면 화면마다 캡슐 폭이 달라지고 가운데 제목을 밀어낸다.
                    Menu {
                        Button(.courseClaudeAsk, systemImage: "sparkle") { claude = true }
                        tools
                    } label: {
                        Label(.menuMore, systemImage: "ellipsis")
                    }
                }
                .folded(folded)
            }
            .safeAreaBar(edge: .bottom, spacing: 0) {
                if workspace.recorder.isActive {
                    HStack(spacing: 0) {
                        RecordingCapsule(workspace: workspace, expanded: true, openCard: openRecording) { EmptyView() }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.s)
                }
            }
            .overlay(alignment: .leading) { if let back { EdgeSwipe(back: back) } }
            .background(Theme.Palette.page)
            .background { TabBarFold(folded: folded, folds: folds, front: front) }
            .statusBarHidden(folded)
            .onChange(of: navigator.current) { folded = false }
            .onChange(of: voiceOver) { folded = false }
            .onPreferenceChange(FoldsBars.self) { folds = $0 }
    }
}

// 화면들이 NavigationStack에 있지 않아 시스템의 가장자리 밀기가 없다. 본문에 제스처를 붙이면 스크롤과 다투므로 옆 여백
// 폭의 띠에만 둔다.
private struct EdgeSwipe: View {
    let back: () -> Void

    var body: some View {
        Color.clear
            .frame(width: Theme.Space.m)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: Theme.Space.m).onEnded { drag in
                    if drag.translation.width > Theme.Size.touchTarget, abs(drag.translation.height) < drag.translation.width { back() }
                }
            )
            .accessibilityHidden(true)
    }
}
#endif
