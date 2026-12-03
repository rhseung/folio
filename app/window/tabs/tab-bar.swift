import FolioDomain
import SwiftUI

struct TabBar: View {
    let tabs: WindowTabs
    let workspace: Workspace
    let toolbar: ToolbarRow
    let moveToWindow: (UUID) -> Void
    var nameLayout: (TabPanes) -> Void = { _ in }
    var manageLayouts: () -> Void = {}
    @State private var sizes = TabSizes()
    @State private var hovered: UUID?

    static let gap = Theme.Space.s
    static let plus = "plus"
    // image의 폭이 아니라 실제로 칠한 폭을 쓴다. image 폭에는 기호의 side bearing이 양쪽 2point씩 들어 있어, +가 capsule
    // 사이의 간격보다 더 멀리 놓였다.
    static let plusInk = inkWidth(of: plus, size: Theme.Glyph.toolbarSize)

    static func inkWidth(of symbol: String, size: CGFloat) -> CGFloat {
        #if os(iOS)
        guard let image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .regular)),
            let cg = image.cgImage
        else { return size }
        let width = cg.width, height = cg.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard
            let context = CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return size }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        let inked = (0..<width).filter { x in (0..<height).contains { pixels[($0 * width + x) * 4 + 3] > 127 } }
        guard let first = inked.first, let last = inked.last else { return size }
        return CGFloat(last + 1 - first) / image.scale
        #else
        guard
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: size, weight: .regular))
        else { return size }
        let scale = 4
        guard
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(image.size.width) * scale,
                pixelsHigh: Int(image.size.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return size }
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        let inked = (0..<rep.pixelsWide).filter { x in
            (0..<rep.pixelsHigh).contains { (rep.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.5 }
        }
        guard let first = inked.first, let last = inked.last else { return size }
        return CGFloat(last + 1 - first) / CGFloat(scale)
        #endif
    }

    var body: some View {
        let others = tabs.ids.filter { $0 != tabs.selected }
        // 맞춤이 바뀔 때만 바뀌고, 창이 지나는 모든 폭마다 바뀌지는 않는다. live resize의 frame마다 탭을 다시 그리는 비용은
        // frame이 감당하지 못한다(항목의 메뉴 형태를 매번 다시 만들던 AppKit 툴바에서는 창이 초당 몇 frame으로 떨어졌다).
        let placement = toolbar.placement
        let fit = placement.fit
        let share = CGFloat(fit.share)
        let shown = Array(others.prefix(fit.shown))
        let hidden = Array(others.dropFirst(fit.shown))
        let row = tabs.ids.filter { $0 == tabs.selected || shown.contains($0) }
        HStack(spacing: Self.gap) {
            ForEach(row, id: \.self) { id in
                Group {
                    if id == tabs.selected { front(share: share) } else { tab(id, share: share) }
                }
                #if os(macOS) && (DEBUG || RESIZE_PROBE)
                .background { if id == row.first { ResizeMarker(name: "firstTab") } }
                #endif
                #if DEBUG && os(macOS)
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: {
                    if id == tabs.selected { LayoutSnapshots.selectedTab = $0 }
                }
                #endif
                .onHover { inside in
                    if inside { hovered = id } else if hovered == id { hovered = nil }
                }
                .tabDrag(tabs.dragging, .tab(id))
                // iPad의 창은 위쪽 가운데 손잡이로만 끌려 탭과 겹치지 않는다.
                #if os(macOS)
                .holdsTitleDrag(id)
                #endif
                .contextMenu { menu(id) }
            }
            if !hidden.isEmpty { more(hidden) }
            Button(.tabsNew, systemImage: Self.plus) { tabs.open() }
                .labelStyle(.iconOnly)
                .buttonStyle(.toolbar)
                .help(Text(.tabsNewHelp))
                .padding(.leading, placement.newTabSpacing - Self.gap)
                #if os(macOS) && (DEBUG || RESIZE_PROBE)
            .background { ResizeMarker(name: "newTab") }
                #endif
        }
        .coordinateSpace(.named(Self.space))
        .tabDragStrip(tabs.dragging, row: row)
        .background { measures(others) }
        .onChange(of: tabs.ids.count, initial: true) { report() }
        .onChange(of: tabs.ids) { _, ids in
            report()
            tabs.dragging.keep(Set(ids))
        }
        .animation(tabs.dragging.placing == nil ? Theme.Motion.standard : nil, value: tabs.ids)
        .animation(Theme.Motion.quick, value: hovered)
        #if os(macOS)
        .modifier(MarksClearing(tabs: tabs))
        #endif
        .frame(width: placement.width, alignment: .leading)
        .padding(.leading, placement.lead)
    }

    static let space = "tabs"

    func entry(_ id: UUID) -> Navigator.Entry { tabs.navigator(id)?.current ?? Navigator.Entry(link: .place(.today)) }

    // 잰 값에서 바로 알린다. 재는 callback에서 설정한 state는 body에 늦게 닿거나 닿지 않았고, 줄이 앞 탭을 오래전 폭에 묶어
    // strip이 검색 칸 위로 넘어갔다.
    func report() {
        let others = tabs.ids.filter { $0 != tabs.selected }
        let measures = ToolbarRow.Measures(front: .single, others: others.map { _ in .single }, more: sizes.more)
        if measures != toolbar.measures { toolbar.measures = measures }
    }

    static let closeSize = Theme.Size.tile

    @ViewBuilder func front(share: CGFloat) -> some View {
        if let panes = tabs.front, panes.count > 1 {
            joined(panes, share: share)
        } else {
            frontLabel(width: share)
        }
    }

    func frontLabel(width: CGFloat?) -> some View {
        let entry = entry(tabs.selected)
        let place = workspace.tabMark(of: entry)
        return HStack(spacing: Theme.Space.tight) {
            PlaceIcon(place: place)
            TabName(name: workspace.tabTitle(of: entry))
                .font(Theme.Typeface.bodyStrong)
                .foregroundStyle(Theme.Palette.text)
            if tabs.count > 1 { closeButton(tabs.selected) }
        }
        .padding(.leading, Theme.Space.s)
        .padding(.trailing, tabs.count > 1 ? Theme.Space.xs : Theme.Space.m)
        .frame(width: width, height: Theme.Size.toolbarButton)
        .tabSurface(front: true)
    }

    func joined(_ panes: TabPanes, share: CGFloat) -> some View {
        let names = Self.namesPanes(panes.count, width: share)
        return SegmentRow {
            ForEach(Segment.all(panes, workspace: workspace, playing: tabs.playingPanes)) { segment in
                if segment.index > 0 { SegmentRule() }
                TabSegment(
                    mark: segment.mark, focused: segment.index == panes.focus, playing: segment.playing, showsName: names,
                    select: { panes.press(pane: segment.id) }, close: { panes.close(pane: segment.id) },
                    pause: { [tabs] in tabs.pause(pane: segment.id) }
                )
                .tabDrag(tabs.dragging, .pane(segment.id, of: tabs.selected))
                .contextMenu {
                    if let i = panes.ids.firstIndex(of: segment.id) {
                        PaneMenu(panes: panes, index: i) { [tabs] navigator, columns in
                            tabs.open(navigator, columns: columns, fromLink: true)
                        }
                    }
                    Divider()
                    LayoutMenu(choices: workspace.layoutChoices(for: panes, save: { nameLayout(panes) }, manage: manageLayouts))
                }
                .layoutValue(key: SegmentRow.Shares.self, value: true)
            }
        }
        // 칸이 여럿인 탭에는 탭을 닫는 ×를 두지 않는다. 칸마다 닫는 ×와 나란히 있으면 어느 것이 탭을 닫는지 알 수 없었다.
        // 탭은 메뉴와 ⌘W로 닫는다.
        .padding(.horizontal, Theme.Space.xs)
        .frame(width: share, height: Theme.Size.toolbarButton)
        .tabSurface(front: true)
    }

    // 뷰 안에서 자리로 칸을 읽지 않는다. 칸이 닫힐 때 SwiftUI가 그 segment를 예전 자리로 한 번 더 실행했고, 그 자리가 칸
    // 목록의 끝을 넘어 앱이 비정상 종료되었다. 그래서 `ForEach`에 넘기기 전에 칸에서 읽는다.
    struct Segment: Identifiable {
        let id: UUID
        let index: Int
        let mark: Crumb
        let playing: Bool

        @MainActor static func all(_ panes: TabPanes, workspace: Workspace, playing: Set<UUID>) -> [Segment] {
            panes.ids.indices.map { i in
                Segment(
                    id: panes.ids[i], index: i, mark: workspace.paneMark(of: panes.navigators[i].current, trail: panes.trails[i]),
                    playing: playing.contains(panes.ids[i]))
            }
        }
    }

    // Shift나 ⌘를 누르고 누른 탭은 고르지 않고 합칠 탭으로 표시한다. 터치에는 수식 키가 없어 탭 메뉴의 합치기와 끌기를 쓴다.
    func pick(_ id: UUID) {
        // 끌기를 끝낸 mouse-up은 누르기가 아니다. 놓은 탭은 제자리에 들어간 뒤 `TabDrag`가 고른다.
        guard tabs.dragging.dragged == nil, !tabs.dragging.settling else { return }
        #if os(macOS)
        if !NSEvent.modifierFlags.isDisjoint(with: [.shift, .command]) { return tabs.mark(id) }
        #endif
        tabs.select(id)
    }

    func closeButton(_ id: UUID) -> some View {
        Button {
            tabs.close(id)
        } label: {
            Image(systemName: "xmark").font(Theme.Glyph.small)
                .frame(width: Self.closeSize, height: Self.closeSize)
                .contentShape(.circle)
        }
        .buttonStyle(.pointing(.plain))
        .foregroundStyle(Theme.Palette.chromeText)
        .help(Text(.tabsCloseHelp))
        .accessibilityLabel(Text(.tabsClose))
    }

    // 고르지 않은 탭도 포인터를 올리면 닫는 ×가 이름 끝에 겹쳐 뜬다. 자리를 따로 두지 않아 이름이 좁아지지 않는다. 재생 중인
    // 탭은 그 자리에 스피커가 있다.
    @ViewBuilder func tab(_ id: UUID, share: CGFloat) -> some View {
        let entry = entry(id)
        let title = workspace.tabTitle(of: entry)
        let name = tabs.panes(id).flatMap(workspace.presetName(of:)) ?? title
        let playing = tabs.playing.contains(id)
        if let panes = tabs.panes(id), panes.count > 1 {
            let closes = hovered == id
            joinedLabel(id, panes: panes, width: share, closes: closes)
                .overlay(alignment: .trailing) { if closes { closeButton(id).padding(.trailing, Theme.Space.xs) } }
                .help(name)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(name)
        } else {
            let closes = hovered == id && !playing
            Button {
                pick(id)
            } label: {
                label(entry, title: title, width: share, marked: tabs.marked.contains(id), playing: playing, closes: closes)
            }
            .buttonStyle(.pointing(.plain))
            // 탭의 label 안에 둔 버튼은 탭을 고르므로, label이 남긴 자리 위에 별도의 버튼으로 둔다.
            .overlay(alignment: .trailing) {
                if playing { speaker(id) } else if closes { closeButton(id).padding(.trailing, Theme.Space.xs) }
            }
            .help(name)
            .accessibilityLabel(name)
        }
    }

    // 이름 붙인 배치면 칸 아이콘과 배치 이름을, 아니면 칸마다 아이콘과 이름을 둔다.
    static func namesPanes(_ count: Int, width: CGFloat) -> Bool {
        TabFit.namesPanes(count, width: Double(width), least: Double(Theme.Size.paneName))
    }

    func joinedLabel(_ id: UUID, panes: TabPanes, width: CGFloat, closes: Bool) -> some View {
        let segments = Segment.all(panes, workspace: workspace, playing: tabs.playingPanes)
        return Group {
            if let preset = workspace.presetName(of: panes) {
                HStack(spacing: 0) {
                    ForEach(segments) { segment in
                        if segment.index > 0 { SegmentRule() }
                        segmentIcon(segment, tab: id).padding(.horizontal, Theme.Space.xs)
                    }
                    Button {
                        pick(id)
                    } label: {
                        TabName(name: preset)
                    }
                    .padding(.leading, Theme.Space.xxs)
                    .padding(.trailing, Theme.Space.xs)
                }
            } else {
                let names = Self.namesPanes(panes.count, width: width)
                SegmentRow {
                    ForEach(segments) { segment in
                        if segment.index > 0 { SegmentRule() }
                        HStack(spacing: Theme.Space.tight) {
                            segmentIcon(segment, tab: id)
                            if names {
                                Button {
                                    pick(id)
                                } label: {
                                    TabName(name: segment.mark.title)
                                }
                            }
                        }
                        // 고른 탭의 마디(`TabSegment`)와 같은 여백이어야 탭을 고를 때 아이콘과 이름이 옆으로 밀리지 않는다.
                        .frame(maxWidth: .infinity, alignment: names ? .leading : .center)
                        .padding(.leading, names ? Theme.Space.s : Theme.Space.xs)
                        .padding(.trailing, Theme.Space.xs)
                        .layoutValue(key: SegmentRow.Shares.self, value: true)
                    }
                }
            }
        }
        .buttonStyle(.pointing(.plain))
        .fadesTrailing(over: closes ? Theme.Space.s : 0, hiding: closes ? Self.closeSize : 0)
        .padding(.horizontal, Theme.Space.xs)
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.chromeText)
        .frame(width: width, height: Theme.Size.toolbarButton)
        .tabSurface(front: tabs.marked.contains(id))
        .contentShape(.capsule)
        .onTapGesture { pick(id) }
    }

    @ViewBuilder func segmentIcon(_ segment: Segment, tab id: UUID) -> some View {
        if segment.playing {
            Button {
                tabs.pause(pane: segment.id)
            } label: {
                speakerIcon.contentShape(.rect)
            }
            .help(Text(.tabsPause))
            .accessibilityLabel(Text(.tabsPause))
        } else {
            Button {
                pick(id)
            } label: {
                PlaceIcon(place: segment.mark).contentShape(.rect)
            }
            .accessibilityLabel(segment.mark.title)
        }
    }

    @ViewBuilder func label(
        _ entry: Navigator.Entry, title: String, width: CGFloat, marked: Bool = false, playing: Bool = false, closes: Bool = false
    )
        -> some View
    {
        let place = workspace.tabMark(of: entry)
        HStack(spacing: Theme.Space.tight) {
            PlaceIcon(place: place)
            TabName(name: title)
        }
        // ×는 캡슐 끝에서 `Space.xs`만큼 들어와 있고, 이름은 `Space.m`만큼 들어와 있다.
        .fadesTrailing(over: closes ? Theme.Space.s : 0, hiding: closes ? Self.closeSize + Theme.Space.xs - Theme.Space.m : 0)
        .padding(.leading, Theme.Space.s)
        .padding(.trailing, playing ? Theme.Space.xs + Self.closeSize + Theme.Space.xs : Theme.Space.m)
        .frame(width: width)
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.chromeText)
        .frame(height: Theme.Size.toolbarButton)
        .tabSurface(front: marked)
        .contentShape(.capsule)
    }

    static let speakerSymbol = "speaker.wave.2.fill"

    var speakerIcon: some View { LineIcon(symbol: Self.speakerSymbol).foregroundStyle(Theme.Palette.chromeIcon) }

    func speaker(_ id: UUID) -> some View {
        Button {
            tabs.pause(id)
        } label: {
            Image(systemName: Self.speakerSymbol).font(Theme.Glyph.small)
                .frame(width: Self.closeSize, height: Self.closeSize)
                .contentShape(.circle)
        }
        .buttonStyle(.pointing(.plain))
        .foregroundStyle(Theme.Palette.chromeText)
        .padding(.trailing, Theme.Space.xs)
        .help(Text(.tabsPause))
        .accessibilityLabel(Text(.tabsPause))
    }

    func menuItem(_ id: UUID) -> (name: String, symbol: String) {
        let entry = entry(id)
        let place = workspace.tabMark(of: entry)
        let name = tabs.panes(id).flatMap(workspace.presetName(of:)) ?? workspace.tabTitle(of: entry)
        return (name, tabs.playing.contains(id) ? Self.speakerSymbol : place.symbol ?? CourseMark.defaultIcon)
    }

    func more(_ hidden: [UUID]) -> some View {
        Menu {
            ForEach(hidden, id: \.self) { id in
                let item = menuItem(id)
                Button(item.name, systemImage: item.symbol) { tabs.select(id) }
            }
        } label: {
            moreLabel(hidden.count)
        }
        .menuStyle(.button)
        // `.pointing(.plain)`이 아니라 plain을 쓴다. custom style은 메뉴를 pop-up button으로 되돌리고, 그 여백 때문에 capsule이
        // 잰 폭보다 넓게, 이웃과도 더 멀리 그려졌다.
        .buttonStyle(.plain)
        .pointingHand()
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text(.tabsMore(hidden.count)))
        .accessibilityLabel(Text(.tabsMore(hidden.count)))
    }

    func moreLabel(_ n: Int) -> some View {
        Text(.tabsMoreCount(n))
            .monospacedDigit()
            .font(Theme.Typeface.body)
            .foregroundStyle(Theme.Palette.chromeText)
            .toolbarField()
    }

    func menu(_ id: UUID) -> some View {
        Group {
            if tabs.playing.contains(id) { Button(.tabsPause) { tabs.pause(id) }; Divider() }
            Button(.tabsClose) { tabs.close(id) }
            Button(.tabsCloseOthers) { tabs.closeOthers(than: id) }.disabled(tabs.count < 2)
            Divider()
            if !tabs.marked.isEmpty, id == tabs.selected || tabs.marked.contains(id) {
                Button(.tabsMergeMarked(tabs.marked.count + 1)) { tabs.mergeMarked(into: id) }
            }
            mergeMenu(into: id)
            Button(.tabsMoveToWindow) { moveToWindow(id) }.disabled(tabs.count < 2)
            if let panes = tabs.panes(id) {
                Divider()
                LayoutMenu(choices: workspace.layoutChoices(for: panes, save: { nameLayout(panes) }, manage: manageLayouts))
            }
        }
    }

    func mergeMenu(into id: UUID) -> some View {
        let others = tabs.ids.filter { $0 != id }
        return Menu(String(localized: .tabsMerge)) {
            ForEach(others, id: \.self) { other in
                let item = menuItem(other)
                Button(item.name, systemImage: item.symbol) { tabs.merge(other, into: id) }
            }
        }
        .disabled(others.isEmpty)
    }

    func measures(_ others: [UUID]) -> some View {
        ZStack {
            moreLabel(max(others.count, 10)).fixedSize()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) {
                    sizes.more = $0; report()
                }
        }
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if os(macOS)
// 수식 키 없이 창의 다른 곳을 누르면 함께 고른 표시를 푼다. 탭 줄 밖의 클릭은 SwiftUI 뷰가 받지 못해 AppKit에서 본다.
// 메뉴는 다른 창에서 뜨므로 합치기 항목을 누르는 클릭은 여기에 오지 않는다.
private struct MarksClearing: ViewModifier {
    let tabs: WindowTabs
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [tabs] event in
                    if event.window === tabs.dragging.window, event.modifierFlags.isDisjoint(with: [.shift, .command]) {
                        tabs.clearMarks()
                    }
                    return event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}
#endif

private struct TabSegment: View {
    let mark: Crumb
    let focused: Bool
    let playing: Bool
    let showsName: Bool
    let select: () -> Void
    let close: () -> Void
    let pause: () -> Void
    @State private var hovering = false

    static let height = Theme.Size.toolbarButton - Theme.Space.s
    static let close = Theme.Space.l

    // 닫기 버튼에 자리를 따로 두지 않고 마우스를 올린 칸의 끝에 겹친다. 자리를 두면 안 보이는 버튼 몫만큼 이름이 좁아지고,
    // 이름이 없는 칸은 아이콘이 가운데에서 밀려 고른 탭과 고르지 않은 탭의 아이콘 자리가 달랐다.
    var body: some View {
        ZStack(alignment: showsName ? .trailing : .center) {
            content
                .frame(maxWidth: .infinity, alignment: showsName ? .leading : .center)
                .opacity(hovering && !showsName ? 0 : 1)
                .fadesTrailing(over: hovering && showsName ? Theme.Space.s : 0, hiding: hovering && showsName ? Self.close : 0)
            closeButton.opacity(hovering ? 1 : 0).allowsHitTesting(hovering)
        }
        .padding(.leading, showsName ? Theme.Space.s : Theme.Space.xs)
        .padding(.trailing, Theme.Space.xs)
        .frame(height: Self.height)
        .contentShape(.rect)
        .onTapGesture(perform: select)
        .accessibilityAddTraits(.isButton)
        .onHover { hovering = $0 }
        .animation(Theme.Motion.quick, value: hovering)
    }

    var content: some View {
        HStack(spacing: Theme.Space.tight) {
            if playing {
                speakerButton.foregroundStyle(focused ? mark.dot ?? Theme.Palette.chromeSelected : Theme.Palette.textSecondary)
            }
            Button(action: select) {
                HStack(spacing: Theme.Space.tight) {
                    if !playing { PlaceIcon(place: mark, tint: focused ? nil : Theme.Palette.textSecondary) }
                    if showsName { TabName(name: mark.title) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pointing(.plain))
            .help(mark.title)
            .accessibilityLabel(mark.title)
        }
        .font(focused ? Theme.Typeface.bodyStrong : Theme.Typeface.body)
        .foregroundStyle(focused ? Theme.Palette.text : Theme.Palette.textSecondary)
    }

    var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark").font(Theme.Glyph.small)
                .frame(width: Self.close, height: Self.close)
                .contentShape(.circle)
        }
        .buttonStyle(.pointing(.plain))
        .foregroundStyle(Theme.Palette.textSecondary)
        .help(Text(.panesClose))
        .accessibilityLabel(Text(.panesClose))
    }

    var speakerButton: some View {
        Button(action: pause) {
            LineIcon(symbol: TabBar.speakerSymbol).contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .help(Text(.tabsPause))
        .accessibilityLabel(Text(.tabsPause))
    }
}

// 넘치는 이름은 말줄임표 없이 끝을 흐리게 지운다. 탭이 좁으면 "기…"처럼 말줄임표가 이름보다 눈에 띄었다. 이름 뒤에
// `Spacer`를 두지 않고 이름이 남는 폭을 모두 받는다. `Spacer`를 두면 HStack이 남는 폭을 둘에 나눠, 자리가 있는데도 이름이
// 줄었다.
private struct TabName: View {
    let name: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(name).lineLimit(1).fixedSize()
            // 숨긴 글이 줄어들 수 있는 폭과 한 줄 높이를 정하고, 그 위에 줄이지 않은 글을 잘라 그린다.
            Text(name).lineLimit(1).hidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) { Text(name).lineLimit(1).fixedSize() }
                .clipped()
                .fadesTrailing(over: Theme.Space.l)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    // 끝의 `hiding`만큼은 보이지 않고, 그 앞 `over`만큼이 점점 흐려진다.
    fileprivate func fadesTrailing(over: CGFloat, hiding: CGFloat = 0) -> some View {
        mask {
            HStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: over)
                Color.clear.frame(width: hiding)
            }
        }
    }
}

// 칸 사이의 선과 닫기 버튼은 그려진 폭 그대로 두고, 남는 폭을 칸들이 `TabFit.split`으로 나눈다. `HStack`은 늘어날 수 있는
// 자식에게 폭을 똑같이 나눠, 짧은 이름 옆에 빈 폭이 남는데도 긴 이름이 줄었다.
private struct SegmentRow: Layout {
    struct Shares: LayoutValueKey { static let defaultValue = false }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(
            width: proposal.width ?? ideal.map(\.width).reduce(0, +),
            height: proposal.height ?? ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let fixed = subviews.indices.filter { !subviews[$0][Shares.self] }.map { ideal[$0] }.reduce(0, +)
        let shared = subviews.indices.filter { subviews[$0][Shares.self] }
        var widths = ideal
        let split = TabFit.split(max(0, bounds.width - fixed), ideals: shared.map { Double(ideal[$0]) })
        for (i, width) in zip(shared, split) { widths[i] = width }
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}

private struct SegmentRule: View {
    var body: some View {
        Theme.Palette.text.opacity(Theme.Opacity.edge)
            .frame(width: 1, height: Theme.Space.l)
            .padding(.horizontal, Theme.Space.xxs)
    }
}

private extension View {
    func tabSurface(front: Bool) -> some View {
        background(Theme.Palette.text.opacity(front ? Theme.Opacity.tint : Theme.Opacity.wash), in: .capsule)
            .overlay { Capsule().strokeBorder(Theme.Palette.text.opacity(Theme.Opacity.edge)) }
    }
}
