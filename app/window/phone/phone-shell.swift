#if os(iOS)
import FolioDomain
import SwiftUI

extension RootView {
    var phoneSelection: Binding<PhoneTab> {
        Binding {
            if phoneSearching { return .search }
            return tabs.phone.first { $0.value == tabs.selected }?.key ?? PhoneTab.home(of: navigator.screen)
        } set: { tab in
            let again = !phoneSearching && tabs.phone[tab] == tabs.selected
            showPhoneTab(tab)
            if again { navigator.back(navigator.history.back.count) }
        }
    }

    func showPhoneTab(_ tab: PhoneTab) {
        phoneSearching = tab == .search
        guard tab != .search else { return }
        settlePhoneTabs()
        if let id = tabs.phone[tab] { tabs.select(id) }
    }

    func settlePhoneTabs() {
        tabs.settlePhone { tab in
            let link = phoneRoot(tab)
            return workspace.entry(for: link) ?? Navigator.Entry(link: link)
        }
    }

    func phoneRoot(_ tab: PhoneTab) -> AppLink {
        switch tab {
        case .today, .search: .place(.today)
        case .lms: .place(.lms)
        case .courses: workspace.currentSemester.map { AppLink(.semester, $0.id) } ?? .place(.people)
        case .more: .place(.more)
        }
    }

    func phoneRoute(_ entry: Navigator.Entry) -> Navigator? {
        guard sizeClass == .compact else { return nil }
        let screen = Screen(entry)
        guard let tab = PhoneTab.root(of: screen) ?? (phoneSearching ? PhoneTab.home(of: screen) : nil) else { return nil }
        showPhoneTab(tab)
        guard let id = tabs.phone[tab], let navigator = tabs.navigator(id) else { return nil }
        if PhoneTab.root(of: screen) != nil, navigator.screen != screen,
            let at = navigator.history.back.lastIndex(where: { Screen($0) == screen })
        {
            navigator.back(navigator.history.back.count - at)
        }
        return navigator
    }

    var phoneShell: some View {
        TabView(selection: phoneSelection) {
            Tab(value: PhoneTab.today) {
                phonePage(.today)
            } label: {
                phoneLabel(.today)
            }
            Tab(value: PhoneTab.lms) {
                phonePage(.lms)
            } label: {
                phoneLabel(.lms)
            }
            .badge(workspace.lms.isConnected ? workspace.proposalBoard.count : 0)
            Tab(value: PhoneTab.courses) {
                phonePage(.courses)
            } label: {
                Label(.rootNavCourses, systemImage: "book.closed").environment(\.symbolVariants, .none)
            }
            Tab(value: PhoneTab.more) {
                phonePage(.more)
            } label: {
                phoneLabel(.more)
            }
            Tab(value: PhoneTab.search, role: searchRole) {
                phoneSearch
            } label: {
                Label(.commonSearch, systemImage: "magnifyingglass")
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .onAppear { settlePhoneTabs() }
        .sheet(isPresented: $quickAdding) {
            PhoneQuickAdd(workspace: workspace, course: navigator.current.course).environment(\.phoneShell, true)
        }
        .sheet(isPresented: $showingRecording) {
            RecordingBar(workspace: workspace) { link in
                showingRecording = false
                open(link)
            }
            .padding(Theme.Space.l)
            .padding(.top, Theme.Space.s)
            .fittedSheet()
        }
        .onChange(of: workspace.recorder.isActive) { _, active in if !active { showingRecording = false } }
    }

    func phoneLabel(_ kind: AppLink.Kind) -> some View {
        Label(kind.place?.title ?? "", systemImage: kind.place?.symbol ?? "").environment(\.symbolVariants, .none)
    }

    @ViewBuilder func phonePage(_ tab: PhoneTab) -> some View {
        if let id = tabs.phone[tab], let panes = tabs.panes(id) {
            PhonePage(
                workspace: workspace, panes: panes, front: id == tabs.selected && !phoneSearching, openLink: openLink(from:),
                play: { [tabs] pane, pause in tabs.play(id, pane: pane, pause: pause) },
                openRecording: { showingRecording = true },
                tools: { phoneTools(panes) }
            )
            .environment(\.showSettings) { showSettings($0) }
            .environment(\.showInputGuide) { showInputGuide($0) }
        } else {
            Theme.Palette.page.ignoresSafeArea()
        }
    }

    @ViewBuilder func phoneTools(_ panes: TabPanes) -> some View {
        let navigator = panes.focused
        let course: UUID? = if case .course(let id) = navigator.screen { id } else { nil }
        switch navigator.screen {
        case .lms:
            if workspace.lms.isConnected {
                Button(.lmsSyncNow, systemImage: "arrow.clockwise") { Task { await workspace.syncLMS() } }
            }
        case .more, .settings, .whatsNew:
            EmptyView()
        case .today, .plan, .grades, .requirements, .people, .codes, .semester, .course, .missing:
            Button(.rootQuickAdd, systemImage: "plus") { quickAdding = true }
        }
        // 넓은 창은 칸의 오른쪽 클릭 메뉴로 칸을 닫는다. iPhone에서 열린 칸은 띠가 아니라 누를 메뉴가 없으므로 여기에 둔다.
        if course != nil || panes.count > 1 {
            phoneMenu {
                if let course { CourseMenu(courseId: course, host: .own) }
                if panes.count > 1 {
                    Section { PaneMenu(panes: panes, index: panes.focus) }
                }
            }
        }
    }

    func phoneMenu(@ViewBuilder _ items: () -> some View) -> some View {
        Menu(content: items) { Label(.menuMore, systemImage: "ellipsis") }
    }

    // iOS 27부터 검색 탭은 다른 탭과 한 묶음이 되고, 따로 선 원은 prominent만 만든다.
    private var searchRole: TabRole {
        if #available(iOS 27, *) { .prominent } else { .search }
    }

    private var phoneHome: PhoneTab { tabs.phone.first { $0.value == tabs.selected }?.key ?? .today }

    var phoneSearch: some View {
        PhoneSearch(
            workspace: workspace, close: { showPhoneTab(phoneHome) },
            choose: { link, course in open(link, course: course) })
    }
}
#endif
