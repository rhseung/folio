import FolioActions
import FolioDomain
import Foundation
import Testing

@testable import Folio

@MainActor
struct WindowTabsTests {
    @Test func eachTabKeepsItsOwnHistory() {
        let tabs = WindowTabs(Navigator())
        let first = tabs.selected
        tabs.current.go(Navigator.Entry(link: .place(.grades)))
        tabs.open(Navigator(Navigator.Entry(link: .course(graphTheory), course: graphTheory)))
        #expect(tabs.count == 2)
        #expect(tabs.current.screen == .course(graphTheory))
        #expect(!tabs.current.history.canGoBack)

        tabs.select(first)
        #expect(tabs.current.screen == .grades)
        #expect(tabs.current.backList.map(\.link) == [.place(.today)])
    }

    @Test func closingTheLastTabClosesTheWindow() {
        let tabs = WindowTabs(Navigator())
        var closed = false
        tabs.closeWindow = { closed = true }
        tabs.open()
        tabs.closeSelected()
        #expect(tabs.count == 1 && !closed)
        tabs.closeSelected()
        #expect(tabs.count == 1 && closed)
    }

    @Test func aTabMovedOutTakesItsHistory() {
        let tabs = WindowTabs(Navigator())
        let first = tabs.selected
        #expect(tabs.take(first) == nil)
        tabs.open(Navigator(Navigator.Entry(link: .place(.grades))))
        tabs.current.go(Navigator.Entry(link: .place(.people)))
        let moved = tabs.take(tabs.selected)
        #expect(moved?.focused.backList.map(\.link) == [.place(.grades)])
        #expect(tabs.ids == [first])

        let window = Navigator(history: moved?.focused.history ?? LinkHistory(Navigator.Entry(link: .place(.today))))
        #expect(window.screen == .people && window.history.canGoBack)
    }

    @Test func closesTheOtherTabs() {
        let tabs = WindowTabs(Navigator())
        tabs.open()
        tabs.open()
        let kept = tabs.ids[1]
        tabs.closeOthers(than: kept)
        #expect(tabs.ids == [kept] && tabs.selected == kept)
        #expect(tabs.navigator(kept) != nil)
    }

    @Test func keepsTheRecentScreensAndLetsTheRestGo() {
        let tabs = WindowTabs(Navigator())
        var now = Date(timeIntervalSinceReferenceDate: 0)
        tabs.now = { now }
        tabs.policy = TabKeep.Policy(limit: 2, idle: 600)
        let first = tabs.selected
        for _ in 0..<3 {
            now += 10
            tabs.open()
        }
        #expect(tabs.alive.count == 3 && !tabs.alive.contains(first))

        now += 601
        tabs.tick()
        #expect(tabs.alive == [tabs.selected])

        tabs.select(first)
        #expect(tabs.alive.contains(first))
    }

    @Test func memoryPressureKeepsOnlyTheFront() {
        let tabs = WindowTabs(Navigator())
        tabs.open()
        tabs.open()
        #expect(tabs.alive.count == 3)
        tabs.dropBackground()
        #expect(tabs.alive == [tabs.selected])
    }

    @Test func aPlayingTabStaysBehindAndPausesFromTheStrip() {
        let tabs = WindowTabs(Navigator())
        let player = tabs.selected
        var paused = false
        tabs.play(player, pause: { paused = true })
        tabs.open()
        tabs.dropBackground()
        #expect(tabs.alive == [tabs.selected, player])
        tabs.pause(player)
        #expect(paused)

        tabs.play(player, pause: nil)
        tabs.dropBackground()
        #expect(tabs.alive == [tabs.selected] && tabs.playing.isEmpty)

        tabs.play(player, pause: {})
        tabs.close(player)
        tabs.play(player, pause: nil)
        #expect(tabs.playing.isEmpty)
    }

    @Test func aPlayingPaneIsTheOneMarked() throws {
        let tabs = WindowTabs(Navigator())
        let player = tabs.selected
        let panes = try #require(tabs.panes(player))
        panes.openBeside(Navigator.Entry(link: .course(graphTheory), course: graphTheory))
        let second = panes.ids[1]
        var paused = false
        tabs.play(player, pane: second, pause: { paused = true })
        #expect(tabs.playingPanes == [second] && tabs.playing == [player])
        tabs.pause(pane: panes.ids[0])
        #expect(!paused)
        tabs.pause(player)
        #expect(paused)

        tabs.play(player, pane: second, pause: nil)
        #expect(tabs.playingPanes.isEmpty && tabs.playing.isEmpty)
    }

    @Test func eachTabHasItsOwnTrail() {
        let tabs = WindowTabs(Navigator())
        let first = tabs.selected
        tabs.open()
        tabs.trail(first)?.set(Crumb(title: "노트"), level: 1, owner: UUID())
        #expect(tabs.trail(tabs.selected)?.crumbs.isEmpty == true)
        tabs.close(first)
        #expect(tabs.trail(first) == nil)
    }

    @Test func aMovedTabsWindowRequestSurvivesSaving() throws {
        var history = LinkHistory(Navigator.Entry(link: .place(.today)))
        history.visit(Navigator.Entry(link: .course(graphTheory), course: graphTheory))
        let request = WindowRequest(link: .course(graphTheory), course: graphTheory, history: history)
        let back = try JSONDecoder().decode(WindowRequest.self, from: JSONEncoder().encode(request))
        #expect(back.history == history && back.id == request.id)
    }
}

@MainActor
struct ToolbarRowTests {
    // `onChange`는 변경을 만든 스레드에서 동기적으로 실행된다.
    final class Changes: @unchecked Sendable { var count = 0 }

    func row(width: CGFloat) -> ToolbarRow {
        let row = ToolbarRow()
        row.leadingX = 84
        // row의 trailing inset을 포함해, 검색 필드의 시작에서 창 가장자리까지 360이다.
        row.trailingWidth = 360 - TitleRowEdges.trailing
        row.measures = ToolbarRow.Measures(front: .single, others: [.single, .single, .fixed(32)], more: 60)
        row.windowWidth = width
        return row
    }

    // 새 탭 +와 그 앞 간격을 뺀, 탭이 쓸 수 있는 폭이다.
    func space(_ row: ToolbarRow) -> CGFloat {
        row.room - Theme.Size.toolbarButton
            - CGFloat(TabFit.newTabSpacing(gap: TabBar.gap, button: Theme.Size.toolbarButton, glyph: TabBar.plusInk))
    }

    @Test func aRowAtTheWidestHoldsItsPlaceAsTheWindowResizes() {
        let row = row(width: 2000)
        let wide = row.placement
        #expect(wide.fit == TabFit.Layout(share: Theme.Size.tab, shown: 3, hidden: 0))
        let changes = Changes()
        // 탭이 모두 들어가는 동안에는 창 폭이 바뀌어도 탭이 그대로다.
        for width in stride(from: 2000, through: 1600, by: -4) {
            withObservationTracking {
                _ = row.placement
            } onChange: {
                changes.count += 1
            }
            row.windowWidth = CGFloat(width)
        }
        #expect(changes.count == 0)
        #expect(row.placement == wide)
    }

    @Test func tabsKeepOneWidthAndFoldIntoTheMenu() {
        let row = row(width: 2000)
        var shown: [Int] = []
        for width in stride(from: 2000, through: 900, by: -20) {
            row.windowWidth = CGFloat(width)
            let fit = row.placement.fit
            #expect(fit.shown + fit.hidden == 3 && row.placement.width <= row.room)
            if fit.shown > 0 { #expect(fit.share == Double(Theme.Size.tab), "width \(width) shown \(fit.shown) share \(fit.share)") }
            shown.append(fit.shown)
        }
        #expect(shown.first == 3 && shown.last == 0 && shown == shown.sorted(by: >))

        // 900에서는 다른 탭이 모두 메뉴로 가고, 고른 탭만 메뉴와 그 간격을 뺀 폭까지 줄어든다.
        let alone = ((space(row) - TabBar.gap - 60) / 4).rounded(.down) * 4
        #expect(row.placement.fit == TabFit.Layout(share: min(alone, Theme.Size.tab), shown: 0, hidden: 3))
        #expect(row.placement.lead == CGFloat(TabFit.lead(panelEdge: Theme.Size.sidebar, after: row.historyEnd, gap: Theme.Space.s)))
    }

    @Test func theNewTabGlyphIsMeasuredByItsInk() {
        // 툴바 크기에서 +의 이미지는 폭이 약 17이고, 잉크는 약 13이다.
        #expect((11...14).contains(TabBar.plusInk))
    }

    @Test func theStripNeverTakesTheSearchFieldsRoom() {
        let row = row(width: 1400)
        let least = 44 + 60 + TabBar.gap * 2 + Theme.Size.toolbarButton
        for width in stride(from: 1400, through: 600, by: -4) {
            row.windowWidth = CGFloat(width)
            guard row.room >= least else { break }
            #expect(row.placement.width <= row.room, "at \(width)")
        }
    }

    @Test func aWiderSearchGroupTakesItsRoomFromTheTabs() {
        // 고른 탭만 남아 줄어든 폭에서는 뒤쪽 묶음이 넓어진 만큼 그 탭이 더 준다.
        let row = row(width: 900)
        let room = row.room
        let width = row.placement.width
        row.trailingWidth += 60
        #expect(row.room == room - 60)
        #expect(row.placement.width < width && row.placement.width <= row.room)
    }
}

@MainActor
struct SavedTabsTests {
    let grades = Navigator.Entry(link: .place(.grades))
    let people = Navigator.Entry(link: .place(.people))
    let codes = Navigator.Entry(link: .place(.codes))

    @Test func tabsComeBackWithTheirPanesHistoryAndSelection() throws {
        let tabs = WindowTabs(TabPanes(Navigator(grades)))
        tabs.current.go(people)
        tabs.open(TabPanes(Navigator(codes)))
        let second = tabs.selected
        tabs.front?.openBeside(people)
        tabs.open(TabPanes(Navigator(people)))
        tabs.select(second)

        let suite = "folio.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(SavedTabs.load(from: defaults) == nil)
        tabs.saved.save(to: defaults)
        let saved = try #require(SavedTabs.load(from: defaults))
        #expect(saved == tabs.saved)

        let back = try #require(WindowTabs(saved))
        #expect(back.saved == saved && back.ids.count == 3 && back.selected == back.ids[1])
        #expect(back.front?.navigators.map(\.current) == [codes, people])
        #expect(back.navigator(back.ids[0])?.backList == [grades])
    }

    @Test func nothingIsWrittenWithoutAStore() {
        let tabs = WindowTabs(TabPanes(Navigator(grades)))
        tabs.saved.save(to: nil)
        #expect(SavedTabs.load(from: nil) == nil)
        #expect(WindowTabs(SavedTabs(tabs: [], selected: 0)) == nil)
    }
}

@MainActor
struct TabTitleTests {
    @Test func namesWhatTheTabShows() throws {
        let workspace = try fixtureWorkspace()
        let exam = try #require(workspace.run(ExamAdd(course: graphTheory, title: "중간고사"))?.made)
        #expect(workspace.tabTitle(of: Navigator.Entry(link: AppLink(.exam, exam), course: graphTheory)) == "중간고사")
        let course = try #require(workspace.course(graphTheory))
        let notes = Navigator.Entry(link: .course(graphTheory, page: .notes), course: graphTheory)
        #expect(workspace.tabTitle(of: notes) == "\(AppLink.CoursePage.notes.title) · \(course.title)")
        #expect(workspace.tabMark(of: notes).symbol == CourseTab.notes.symbol && workspace.tabMark(of: notes).dot != nil)
        let overview = Navigator.Entry(link: .course(graphTheory), course: graphTheory)
        #expect(workspace.tabTitle(of: overview) == course.title && workspace.tabMark(of: overview).symbol == course.file.course.icon)
        #expect(workspace.tabTitle(of: Navigator.Entry(link: .place(.grades))) == String(localized: .rootNavGrades))
        #expect(workspace.tabTitle(of: Navigator.Entry(link: .place(.today))) == String(localized: .rootNavToday))
    }

    @Test func aCourseTabWearsTheCoursesMarkAndColor() throws {
        let workspace = try fixtureWorkspace()
        let place = workspace.placeCrumb(of: Navigator.Entry(link: .course(graphTheory), course: graphTheory))
        // 호출마다 만든 색은 서로 같지 않으므로, 색이 있는지만 본다.
        #expect(place.dot != nil)
        #expect(place.symbol == workspace.course(graphTheory)?.file.course.icon)
        #expect(workspace.placeCrumb(of: Navigator.Entry(link: .place(.today))).symbol == "house")
    }
}
