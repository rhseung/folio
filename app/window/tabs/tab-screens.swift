import FolioDomain
import SwiftUI

// 앞의 화면만 보이고 포인터와 키를 받는다. 그렇지 않으면 남겨 둔 화면의 ⌘S나 ⌘E, 그 화면이 보이는 파일의 확대 키가
// 보이지 않는 페이지에 작용한다.
struct TabScreens: View {
    let tabs: WindowTabs
    let workspace: Workspace
    let openLink: (Navigator) -> OpenLinkAction
    @State private var sizes = ScreenSizes()
    #if os(iOS)
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var multipleWindows
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var newTab: ((Navigator, ColumnPrefs) -> Void)? {
        let here: (Navigator, ColumnPrefs) -> Void = { [tabs] navigator, columns in tabs.open(navigator, columns: columns, fromLink: true) }
        #if os(macOS)
        return here
        #else
        if sizeClass == .regular { return here }
        guard multipleWindows else { return nil }
        return { [openWindow] navigator, columns in
            var request = WindowRequest(link: navigator.current.link, course: navigator.current.course, history: navigator.history)
            request.columns = [columns.names]
            openWindow(id: FolioApp.mainWindow, value: request)
        }
        #endif
    }

    // 새 탭을 여는 길이 바뀌면 화면이 든 closure도 새로 받아야 한다.
    private var opens: TabScreen.Opens {
        #if os(macOS)
        .here
        #else
        sizeClass == .regular ? .here : multipleWindows ? .window : .nowhere
        #endif
    }

    var body: some View {
        ZStack {
            ForEach(tabs.ids.filter { tabs.alive.contains($0) }, id: \.self) { id in
                if let panes = tabs.panes(id) {
                    let front = id == tabs.selected
                    let kept = front ? nil : sizes[id]
                    TabScreen(workspace: workspace, tabs: tabs, id: id, panes: panes, opens: opens, openLink: openLink, newTab: newTab)
                        .equatable()
                        .environment(\.tabFront, front)
                        .onGeometryChange(for: CGSize.self, of: \.size) { sizes[id] = $0 }
                        .frame(width: kept?.width, height: kept?.height, alignment: .topLeading)
                        // 안의 화면과 상관없이 창 크기를 준다. 최소 크기가 없으면 뒤의 화면이 stack을 자기 크기로 정해 앞의 화면을 창 밖으로
                        // 밀어냈다.
                        .frame(
                            minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity,
                            alignment: kept == nil ? .center : .topLeading
                        )
                        .opacity(front ? 1 : 0)
                        .allowsHitTesting(front)
                        .disabled(!front)
                        .accessibilityHidden(!front)
                        .zIndex(front ? 1 : 0)
                }
            }
        }
        .onChange(of: tabs.alive) { _, alive in sizes.keep(alive) }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            tabs.contentFrame = $0
        }
        .overlay { MergeMark(tabs: tabs) }
    }
}

// 탭을 고르면 창 전체가 다시 그려지고 `TabScreens`는 새 closure를 받는다. 그대로 넘기면 남겨 둔 모든 탭의 칸 줄이 다시
// 실행되고, 칸 줄이 화면에 주는 closure(`openLink`)도 새것이 되어 화면의 body가 모두 다시 실행된다. 탭 하나를 고르는 데
// 남겨 둔 화면 수만큼 화면을 다시 그렸다. closure는 같은 창과 탭을 가리키므로 비교에서 뺀다.
private struct TabScreen: View, Equatable {
    enum Opens: Equatable {
        case here, window, nowhere
    }

    let workspace: Workspace
    let tabs: WindowTabs
    let id: UUID
    let panes: TabPanes
    let opens: Opens
    let openLink: (Navigator) -> OpenLinkAction
    let newTab: ((Navigator, ColumnPrefs) -> Void)?

    nonisolated static func == (a: TabScreen, b: TabScreen) -> Bool {
        a.id == b.id && a.panes === b.panes && a.tabs === b.tabs && a.workspace === b.workspace && a.opens == b.opens
    }

    var body: some View {
        PaneRow(
            workspace: workspace, panes: panes, openLink: openLink,
            play: { [tabs, id] pane, pause in tabs.play(id, pane: pane, pause: pause) },
            newTab: newTab
        )
    }
}

private struct MergeMark: View {
    let tabs: WindowTabs

    var body: some View {
        let drop = tabs.drop
        GeometryReader { proxy in
            if let drop {
                let shape = RoundedRectangle(cornerRadius: Theme.Radius.floating)
                shape.fill(Theme.Palette.chromeSelected.opacity(Theme.Opacity.tint))
                    .overlay { shape.strokeBorder(Theme.Palette.chromeSelected, lineWidth: 1) }
                    .frame(width: proxy.size.width * drop.share)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: drop.edge == .leading ? .leading : .trailing)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(Theme.Motion.quick, value: drop)
    }
}
