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
            Tab(value: PhoneTab.search, role: .search) { phoneSearch }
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
                tools: { phoneTools(panes.focused) }
            )
            .environment(\.showSettings) { showSettings($0) }
            .environment(\.showInputGuide) { showInputGuide($0) }
        } else {
            Theme.Palette.page.ignoresSafeArea()
        }
    }

    @ViewBuilder func phoneTools(_ navigator: Navigator) -> some View {
        switch navigator.screen {
        case .lms:
            if workspace.lms.isConnected {
                Button(.lmsSyncNow, systemImage: "arrow.clockwise") { Task { await workspace.syncLMS() } }
            }
        case .more, .settings, .whatsNew:
            EmptyView()
        case .today, .plan, .grades, .requirements, .people, .codes, .semester, .course, .missing:
            Button(.rootQuickAdd, systemImage: "plus") { quickAdding = true }
            if case .semester = navigator.screen { phoneSemesters }
        }
    }

    var phoneSemesters: some View {
        Menu {
            ForEach(sidebarSemesters.reversed(), id: \.id) { semester in
                Button(semester.title) { open(AppLink(.semester, semester.id)) }
            }
        } label: {
            Label(.rootSemesters, systemImage: "ellipsis")
        }
    }

    var phoneSearch: some View {
        SearchPalette(
            workspace: workspace, close: { showPhoneTab(.today) }, choose: { link, course in open(link, course: course) }
        )
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.Palette.page.ignoresSafeArea())
    }
}
#endif
