#if os(iOS)
import FolioDomain
import SwiftUI

extension RootView {
    func touchShell(@ViewBuilder content: () -> some View) -> some View {
        Group {
            if sizeClass == .compact {
                phoneShell
            } else {
                padShell(content: content)
            }
        }
        #if DEBUG
        .task {
            // `simctl openurl`은 시스템 요청에서 멈추므로, 창 스냅숏에서는 `FOLIO_OPEN`의 링크를 차례로 연다.
            let env = ProcessInfo.processInfo.environment
            try? await Task.sleep(for: .seconds(1))
            if let name = env["FOLIO_PHONE_TAB"], let tab = PhoneTab(rawValue: name) {
                showPhoneTab(tab)
            }
            guard let links = env["FOLIO_OPEN"] else { return }
            for word in links.split(separator: " ") {
                if let url = URL(string: String(word)), let link = AppLink(url: url) { open(link) }
            }
        }
        #endif
    }

    // MARK: iPad

    // NavigationSplitView를 쓰지 않는다. 화면들에는 NavigationStack이 없어 그 toolbar를 채우지 못했고, 창에 검색, 탭, 도구가
    // 보이지 않았다.
    func padShell(@ViewBuilder content: () -> some View) -> some View {
        let page = content()
        return GeometryReader { window in
            // 세로로 세운 iPad는 본문 폭이 모자라 사이드바를 조금 좁힌다.
            let side = window.size.width < window.size.height ? Theme.Size.sidebarNarrow : Theme.Size.sidebar
            padColumns(side: side, page: page)
        }
    }

    func padColumns(side: CGFloat, page: some View) -> some View {
        VStack(spacing: 0) {
            padRow(side: side)
            HStack(spacing: 0) {
                if sidebarOpen {
                    sidebar
                        .scrollContentBackground(.hidden)
                        .frame(width: side)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                page
                    .padding([.trailing, .bottom], Theme.Size.panelInset)
                    .padding(.leading, sidebarOpen ? 0 : Theme.Size.panelInset)
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .background(Theme.Palette.frame.ignoresSafeArea())
        .animation(Theme.Motion.standard, value: sidebarOpen)
    }

    func padRow(side: CGFloat) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: Self.historyGap) {
                Button(sidebarOpen ? .rootSidebarClose : .rootSidebarOpen, systemImage: "sidebar.leading") { sidebarOpen.toggle() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.toolbar)
                    .toolbarGroup()
                HistoryButtons(navigator: navigator) { workspace.title(of: $0) }
            }
            TabBar(
                tabs: tabs, workspace: workspace, toolbar: row, moveToWindow: moveToWindow,
                nameLayout: { namingLayout = $0 }, manageLayouts: manageLayouts)
            Spacer(minLength: 0)
            HStack(spacing: Theme.Space.s) {
                if let manual = StudyTracker.shared.manual {
                    ManualTimerButton(courseID: manual.courseId)
                        .buttonStyle(.toolbar)
                        .toolbarGroup()
                }
                recordButton
                padTools
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { row.trailingWidth = $0 }
        }
        .padding(.leading, padLead)
        .padding(.trailing, TitleRowEdges.trailing)
        .frame(height: Theme.Size.toolbarRow)
        // 탭과 본문 패널 사이를 왼쪽 버튼 묶음과 검색 칸 사이(줄 안의 4pt와 이 8pt)와 같게 둔다.
        .padding(.bottom, Theme.Space.s)
        .onGeometryChange(for: CGFloat.self, of: { $0.containerCornerInsets.topLeading.width }) { windowControls = $0 }
        .onChange(of: padLead, initial: true) { _, lead in row.leadingX = lead }
        .onChange(of: windowWidth, initial: true) { _, width in row.windowWidth = width }
        .onChange(of: sidebarOpen, initial: true) { row.panelEdge = sidebarOpen ? side : Theme.Size.panelInset }
        .onChange(of: side) { row.panelEdge = sidebarOpen ? side : Theme.Size.panelInset }
    }

    var padLead: CGFloat { max(TitleRowEdges.lead(fullScreen: true), windowControls) }

    var padTools: some View {
        HStack(spacing: Theme.Space.xxs) {
            Button(.rootQuickAdd, systemImage: "plus") { quickAdding = true }
                .popover(isPresented: $quickAdding, arrowEdge: .bottom) {
                    QuickAddField(
                        workspace: workspace, defaultCourse: navigator.current.course, showsEmptyChips: true, focusOnAppear: true,
                        floating: true
                    )
                    .padding(Theme.Space.l)
                    .frame(width: Theme.Size.popoverWide)
                    .fixedSize(horizontal: false, vertical: true)
                }
            Menu {
                padMenu
            } label: {
                Label(.rootMore, systemImage: "ellipsis")
            }
        }
        .labelStyle(.iconOnly)
        .toolbarGroup()
        .buttonStyle(.toolbar)
        .menuStyle(.button)
    }

    @ViewBuilder var padMenu: some View {
        if !sidebarOpen {
            Button(.commonSearch, systemImage: "magnifyingglass") { searching = true }
            Divider()
        }
        if StudyTracker.shared.manual == nil, case .course(let id) = selection {
            Button(.timerStart, systemImage: "timer") { StudyTracker.shared.startManual(id, workspace: workspace) }
        }
        if let panes = tabs.front {
            LayoutMenu(choices: workspace.layoutChoices(for: panes, save: { namingLayout = panes }, manage: manageLayouts))
        }
        Divider()
        Button(
            workspace.gradesUnlocked ? .rootLockGrades : .commonUnlockGrades, systemImage: workspace.gradesUnlocked ? "lock.open" : "lock"
        ) {
            if workspace.gradesUnlocked { workspace.lockGrades() } else { Task { await workspace.unlockGrades() } }
        }
        Button(.rootReload, systemImage: "arrow.clockwise") { workspace.reload() }
    }

    var sidebarSearch: some View {
        Button {
            searching = true
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "magnifyingglass")
                Text(.commonSearch)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.Palette.chromeText)
            .padding(.horizontal, Theme.Space.m)
            .frame(height: Theme.Size.toolbarButton)
            .background(Theme.Palette.text.opacity(Theme.Opacity.wash), in: .rect(cornerRadius: Theme.Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.commonSearch))
        .padding(.horizontal, Theme.Space.s)
        .padding(.bottom, Theme.Space.s)
    }
}
#endif
