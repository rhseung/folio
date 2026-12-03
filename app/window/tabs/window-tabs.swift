import FolioDomain
import SwiftUI

@MainActor @Observable
final class WindowTabs {
    private(set) var strip: TabStrip<UUID> {
        didSet {
            if oldValue.selected != strip.selected { left[oldValue.selected] = now() }
            settle()
        }
    }
    private var tabs: [UUID: TabPanes]
    private(set) var alive: Set<UUID>
    @ObservationIgnored private var left: [UUID: Date] = [:]
    private(set) var playing: Set<UUID> = []
    private(set) var playingPanes: Set<UUID> = []
    @ObservationIgnored private var pauses: [UUID: @MainActor () -> Void] = [:]
    @ObservationIgnored var closeWindow: @MainActor () -> Void = {}
    @ObservationIgnored var now: @MainActor () -> Date = { .now }
    @ObservationIgnored var policy = WindowTabs.keep
    @ObservationIgnored var contentFrame: CGRect = .zero
    var drop: MergeDrop?
    // 합치려고 함께 고른 탭이다. 고른 탭이 바뀌면 그때의 표시는 쓰지 않는다.
    private var marks: (from: UUID, ids: Set<UUID>)?
    private(set) var phone: [PhoneTab: UUID] = [:]
    @ObservationIgnored private(set) lazy var dragging = TabDrag(tabs: self)

    enum MergeEdge: Equatable {
        case leading, trailing
    }

    struct MergeDrop: Equatable {
        var edge: MergeEdge
        var share: Double
    }

    // 노트 탭이 가장 비싸다. 미리보기 페이지가 별도의 WebKit process에서 돌아 보통 노트는 약 80MB, 수식과 그림이 많은 긴
    // 노트는 270MB를 쓰고, 과목 페이지는 10MB를 쓴다(`TabMemoryProbe`로 쟀다).
    static let keep = TabKeep.Policy(limit: TabKeep.limit(memory: ProcessInfo.processInfo.physicalMemory), idle: 30 * 60)

    convenience init(_ first: Navigator) { self.init(TabPanes(first)) }

    convenience init?(_ saved: SavedTabs) {
        let all = saved.tabs.map { TabPanes(histories: $0.panes, shares: $0.shares, focus: $0.focus, columns: $0.columns) }
        guard let first = all.compactMap(\.self).first else { return nil }
        self.init(first)
        var ids: [Int: UUID] = [:]
        if let i = all.firstIndex(where: { $0 === first }) { ids[i] = selected }
        for (i, panes) in all.enumerated() where panes !== first {
            guard let panes else { continue }
            open(panes)
            ids[i] = selected
        }
        select(ids[saved.selected] ?? strip.tabs[0])
    }

    var saved: SavedTabs {
        let all = strip.tabs.compactMap { tabs[$0] }.map { panes in
            SavedTabs.Tab(
                panes: panes.navigators.map(\.history), shares: panes.shares, focus: panes.focus, columns: panes.columns.map(\.names))
        }
        return SavedTabs(tabs: all, selected: strip.selectedIndex)
    }

    init(_ first: TabPanes) {
        let id = UUID()
        strip = TabStrip(id)
        tabs = [id: first]
        alive = [id]
    }

    var selected: UUID { strip.selected }
    var ids: [UUID] { strip.tabs }
    var count: Int { strip.tabs.count }
    var current: Navigator { tabs[strip.selected]?.focused ?? Navigator() }
    var front: TabPanes? { tabs[strip.selected] }

    func panes(_ id: UUID) -> TabPanes? { tabs[id] }
    func navigator(_ id: UUID) -> Navigator? { tabs[id]?.focused }
    func trail(_ id: UUID) -> CrumbTrail? { tabs[id]?.focusedTrail }
    func panes(holding navigator: Navigator) -> TabPanes? { tabs.values.first { $0.index(of: navigator) != nil } }

    func open(_ navigator: Navigator = Navigator(), columns: ColumnPrefs? = nil, fromLink: Bool = false) {
        open(TabPanes(navigator, columns: columns), fromLink: fromLink)
    }

    func open(_ panes: TabPanes, fromLink: Bool = false) {
        let id = UUID()
        tabs[id] = panes
        strip.open(id, afterSelected: fromLink)
    }

    func insert(_ panes: TabPanes, at index: Int) {
        let id = UUID()
        tabs[id] = panes
        strip.insert(id, at: index)
        settlePlaying()
    }

    func openBehind(_ panes: TabPanes) {
        let id = UUID()
        tabs[id] = panes
        strip.openBehind(id)
    }

    func select(_ id: UUID) { strip.select(id) }
    func select(number n: Int) { strip.select(number: n) }
    func selectNext() { strip.selectNext() }
    func selectPrevious() { strip.selectPrevious() }
    func move(_ id: UUID, to index: Int) { strip.move(id, to: index) }

    func close(_ id: UUID) {
        guard strip.close(id) else { return closeWindow() }
        tabs[id] = nil
    }

    func closeSelected() { close(selected) }

    func play(_ id: UUID, pane: UUID? = nil, pause: (@MainActor () -> Void)?) {
        if let pane = pane ?? tabs[id]?.ids.first {
            pauses[pane] = pause
            let on = pause != nil && strip.tabs.contains(id)
            if on != playingPanes.contains(pane) { if on { playingPanes.insert(pane) } else { playingPanes.remove(pane) } }
        }
        settlePlaying()
    }

    private func settlePlaying() {
        let open = Set(strip.tabs.flatMap { tabs[$0]?.ids ?? [] })
        let panes = playingPanes.intersection(open)
        if panes != playingPanes { playingPanes = panes }
        let tabs = Set(strip.tabs.filter { self.tabs[$0]?.ids.contains(where: panes.contains) == true })
        if tabs != playing { playing = tabs }
    }

    func pause(_ id: UUID) {
        for pane in tabs[id]?.ids ?? [] where playingPanes.contains(pane) { pauses[pane]?() }
    }

    func pause(pane: UUID) { pauses[pane]?() }

    func closeOthers(than id: UUID) {
        strip.closeOthers(than: id)
        tabs = tabs.filter { $0.key == id }
    }

    var marked: Set<UUID> {
        guard let marks, marks.from == selected else { return [] }
        return marks.ids.intersection(strip.tabs).subtracting([selected])
    }

    func mark(_ id: UUID) {
        guard id != selected, tabs[id] != nil else { return }
        marks = (selected, marked.symmetricDifference([id]))
    }

    func clearMarks() { if marks != nil { marks = nil } }

    // 고른 탭과 함께 고른 탭을 탭 줄의 순서대로 한 탭의 칸으로 모은다.
    func mergeMarked(into target: UUID) {
        let group = strip.tabs.filter { $0 == selected || marked.contains($0) }
        guard group.count > 1, let at = group.firstIndex(of: target) else { return }
        for id in group[..<at].reversed() { merge(id, into: target, at: .leading) }
        for id in group[(at + 1)...] { merge(id, into: target, at: .trailing) }
        marks = nil
    }

    func canMerge(_ id: UUID, into target: UUID) -> Bool {
        id != target && tabs[id] != nil && tabs[target] != nil
    }

    func merge(_ id: UUID, into target: UUID, at edge: MergeEdge? = nil) {
        guard canMerge(id, into: target), let source = tabs[id], let into = tabs[target] else { return }
        let index =
            switch edge {
            case .leading: 0
            case .trailing: into.count
            case nil: into.focus + 1
            }
        guard into.merge(source, at: index), strip.close(id) else { return }
        tabs[id] = nil
        strip.select(target)
        settlePlaying()
    }

    // 다른 창에서 온 칸들을 지금 탭에 합친다. 같은 창의 탭은 `merge(_:into:at:)`가 탭 줄에서도 지운다.
    func merge(_ panes: TabPanes, at edge: MergeEdge) {
        guard let front, front !== panes else { return }
        front.merge(panes, at: edge == .leading ? 0 : front.count)
        settlePlaying()
    }

    func drop(for id: UUID, at point: CGPoint) -> MergeDrop? {
        guard id != selected, canMerge(id, into: selected), let source = tabs[id] else { return nil }
        return drop(adding: source.count, at: point)
    }

    func drop(adding count: Int, at point: CGPoint) -> MergeDrop? {
        let frame = contentFrame
        guard let front, count > 0, frame.width > 0, frame.minY <= point.y, point.y <= frame.maxY else { return nil }
        let zone = min(Self.mergeZone, frame.width / 3)
        let edge: MergeEdge
        if point.x <= frame.minX + zone { edge = .leading } else if point.x >= frame.maxX - zone { edge = .trailing } else { return nil }
        return MergeDrop(edge: edge, share: Double(count) / Double(count + front.count))
    }

    static let mergeZone = Theme.Size.paneMin / 2

    // 창의 마지막 탭은 창이 닫혀야 떠나므로 `evenLast`면 탭 줄에 둔 채 넘긴다. 받는 창에 넣은 뒤 `closeWindow`를 부른다.
    // 먼저 닫으면 받는 쪽에 넣기 전에 창과 함께 이 모델이 사라질 수 있다.
    func take(_ id: UUID, evenLast: Bool = false) -> TabPanes? {
        guard let panes = tabs[id] else { return nil }
        if count == 1 { return evenLast ? panes : nil }
        guard strip.close(id) else { return nil }
        tabs[id] = nil
        settlePlaying()
        return panes
    }

    func take(pane: UUID, of id: UUID) -> TabPanes? {
        guard let panes = tabs[id], let i = panes.ids.firstIndex(of: pane), panes.count > 1 else { return nil }
        let navigator = panes.navigators[i]
        let columns = panes.columns[i]
        guard panes.close(i) else { return nil }
        settlePlaying()
        return TabPanes(navigator, columns: columns)
    }

    // 넓은 창에서 열어 둔 탭은 제자리에 맞는 것부터 쓴다. 차례로 맞추면 LMS 자리에 노트가 들어간다.
    func settlePhone(root: (PhoneTab) -> Navigator.Entry) {
        var found = phone.filter { strip.tabs.contains($0.value) }
        for tab in PhoneTab.places where found[tab] == nil {
            let taken = Set(found.values)
            found[tab] =
                ([selected] + ids).first { id in
                    !taken.contains(id) && navigator(id).map { PhoneTab.home(of: $0.screen) } == tab
                }
                ?? {
                    let before = Set(ids)
                    openBehind(TabPanes(Navigator(root(tab))))
                    return ids.first { !before.contains($0) }
                }()
        }
        if found != phone { phone = found }
        if !found.values.contains(selected), let id = found[PhoneTab.home(of: current.screen)] { select(id) }
    }

    func tick() { settle() }

    func dropBackground() { settle(pressure: true) }

    private func settle(pressure: Bool = false) {
        left = left.filter { strip.tabs.contains($0.key) }
        let kept = TabKeep.alive(
            selected: strip.selected, alive: alive.intersection(strip.tabs), left: left, now: now(), policy: policy,
            pressure: pressure, playing: playing)
        if kept != alive { alive = kept }
    }
}

extension EnvironmentValues {
    // 탭이 앞에 있는지는 prop이 아니라 이 값으로, 그것을 쓰는 잎(칸의 누름, Claude 패널의 단축키)만 읽는다. 칸 줄의 prop으로
    // 넘기면 탭을 고를 때마다 칸 줄이 화면마다 closure를 새로 만들어, 바뀐 것이 없는 화면의 body가 모두 다시 실행되었다.
    @Entry var tabFront = true
    @Entry var tabPlaying: @MainActor ((@MainActor () -> Void)?) -> Void = { _ in }
}

extension FocusedValues {
    @Entry var windowTabs: WindowTabs?
    @Entry var frontPanes: TabPanes?
}

extension Workspace {
    func placeCrumb(of entry: Navigator.Entry) -> Crumb {
        switch Screen(entry) {
        case .course(let id): Crumb(title: course(id)?.title ?? "", symbol: course(id)?.file.course.icon, dot: accent(id).color)
        case .semester(let id):
            {
                let semester = transcript.semesters.first { $0.id == id }
                return Crumb(title: semester?.title ?? "", symbol: semester?.term == .credited ? "checkmark.seal" : "folder")
            }()
        case .grades: crumb(.grades)
        case .requirements: crumb(.requirements)
        case .people: crumb(.people)
        case .codes: crumb(.codes)
        case .settings: crumb(.settings)
        case .whatsNew: crumb(.whatsNew)
        case .lms: crumb(.lms)
        case .more: crumb(.more)
        case .today: crumb(.today)
        case .plan: crumb(.plan)
        case .missing: Crumb(title: entry.link.string, symbol: "questionmark.folder")
        }
    }

    private func crumb(_ place: AppLink.Kind) -> Crumb { Crumb(title: place.place?.title ?? "", symbol: place.place?.symbol) }

    // 항목은 그 이름을, 장소는 위치 표시의 이름을 보인다. 과목의 구역은 구역 이름을 앞에, 과목 이름을 뒤에 둔다. 과목
    // 이름만 두면 한 과목의 과제, 수업, 노트 탭이 모두 같은 이름이었다. 좁은 탭에서 잘리는 쪽이 과목 이름이어야 한다.
    func tabTitle(of entry: Navigator.Entry) -> String {
        let place = placeCrumb(of: entry).title
        guard let name = linkName(of: entry) else { return place }
        if name.namesItem { return name.text }
        if case .page(let page) = name, page != .overview { return String(localized: .tabsCoursePage(page.title, place)) }
        return place
    }

    // 과목 안을 보는 탭은 그 구역의 아이콘을 과목 색으로 둔다. 과목 아이콘은 개요 탭만 쓴다.
    func tabMark(of entry: Navigator.Entry) -> Crumb {
        let place = placeCrumb(of: entry)
        let page: AppLink.CoursePage? = if case .course = Screen(entry) { entry.link.page ?? entry.link.kind.coursePage } else { nil }
        let symbol = page.flatMap { $0 == .overview ? nil : $0.tab.symbol } ?? place.symbol
        return Crumb(title: tabTitle(of: entry), symbol: symbol, dot: place.dot)
    }
}
