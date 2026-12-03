import FolioAI
import FolioDomain
import SwiftUI

struct WindowClaude: View {
    let workspace: Workspace
    let panes: TabPanes
    let folded: Set<Int>
    // 창의 앞 탭만 여닫는 단축키에 답한다.
    @Environment(\.tabFront) private var front
    @Binding var shown: Bool
    @Binding var incoming: ContextAsk?
    var selection: ContextItem?
    let openLink: (Navigator) -> OpenLinkAction
    @State private var models = ClaudeModels()
    @State private var width = Theme.Size.claudePanel
    @State private var dragBase: CGFloat?
    @Environment(\.phoneShell) private var phone

    static let maxHeight: CGFloat = 720

    var body: some View {
        // 과목을 보는 칸이 없으면 과목 밖 대화다. 색은 과목의 것이 아니라는 표시로 무채색을 쓴다.
        let target = Self.target(panes: panes, folded: folded, workspace: workspace)
        let accent = target.course.map { workspace.accent($0) } ?? .neutral
        Group {
            if phone { sheet(target, accent) } else { floating(target, accent) }
        }
        .courseAccent(accent)
        // 패널을 열기 전에도 단추가 기다리는 제안 수를 보이도록 과목에 들어오면 대화를 읽어 둔다. main actor 밖에서 읽는다.
        .task(id: target.course) {
            await models.load(target.course, workspace: workspace)
        }
    }

    // iPhone은 위 막대의 단추가 여는 시트다. 링크를 따라가면 시트가 화면을 가리므로 닫는다.
    func sheet(_ target: Target, _ accent: CourseAccent) -> some View {
        Color.clear.frame(width: 0, height: 0)
            .sheet(isPresented: $shown) {
                VStack(spacing: 0) {
                    ZStack {
                        Text(verbatim: "Claude").font(Theme.Typeface.sectionTitle)
                        HStack {
                            Button(.commonClose, systemImage: "xmark") { shown = false }.buttonStyle(.glassCircle)
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(.horizontal, Theme.Space.l)
                    .frame(height: Theme.Size.phoneBar)
                    .padding(.top, Theme.Space.s)
                    panel(target, model: models.model(for: target.course, workspace: workspace))
                }
                .courseAccent(accent)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.Palette.page)
            }
            .onChange(of: panes.focused.current) { shown = false }
    }

    func panel(_ target: Target, model: ClaudeModel) -> some View {
        ClaudePanel(
            model: model,
            course: target.course.flatMap { workspace.course($0) }, openNote: target.note,
            alsoOpen: target.alsoOpen, panes: Self.context(panes: panes, folded: folded, workspace: workspace),
            selection: selection, incoming: $incoming,
            showNote: { id in
                if let course = target.course { openLink(panes.focused)(AppLink(.note, id), course: course) }
            },
            // 과목으로 가면 패널이 그 과목의 것으로 바뀌어, 거기서 기다리는 대화를 고른다.
            showCourse: { id in openLink(panes.focused)(AppLink(.course, id), course: id) },
            close: { shown = false }
        )
        // 과목마다 패널을 따로 둔다. 초점을 옮겨도 패널 하나를 유지하면 한 과목에서 더한 맥락(`added`,
        // `removed`)이 다음 과목의 대화로 넘어갔다.
        .id(target.course)
    }

    func floating(_ target: Target, _ accent: CourseAccent) -> some View {
        let waiting = models.model(for: target.course, workspace: workspace).waitingCount
        return VStack(alignment: .trailing, spacing: Theme.Space.m) {
            if shown {
                let model = models.model(for: target.course, workspace: workspace)
                panel(target, model: model)
                    // 유리 안에서는 컨트롤을 단색 채움이 아니라 옅은 색으로 그린다. `floatingGlass()` 안에서 설정해야
                    // 하고, 밖에서 설정하면 유리 대신 옅은 색을 그린다.
                    // 접으면 바깥 패널 없이 입력 칸만 남는다. 입력 칸이 제 유리를 그리도록 유리 위 표시를 끄고, 높이도 입력 칸에 맞춘다.
                    .environment(\.onGlass, !model.compact)
                    // 고정 폭은 좁은 창의 가장자리를 넘었으므로, 칸들이 좁으면 이보다 좁게 둔다.
                    .frame(maxWidth: width, maxHeight: model.compact ? nil : Self.maxHeight)
                    .modifier(PanelGlass(shown: !model.compact))
                    .overlay(alignment: .leading) { resizeHandle }
                    .transition(.scale(scale: 0.9, anchor: .bottomTrailing).combined(with: .opacity))
            }
            Button {
                shown.toggle()
            } label: {
                Image(systemName: shown ? "xmark" : "sparkle")
                    .accessibilityHidden(true)
                    .font(Theme.Glyph.fab)
                    .foregroundStyle(shown ? Theme.Palette.textSecondary : accent.color)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Theme.Size.fab, height: Theme.Size.fab)
                    .glassEffect(.regular.interactive(), in: .circle)
                    // 고른 글이 맥락에 실려 기다리고 있다는 표시다. 패널을 열면 그 글이 "선택" 항목으로 보인다.
                    .overlay(alignment: .topTrailing) {
                        // 대화를 떠나면 그 대화의 제안이 보이지 않으므로, 승인을 기다리는 수를 단추에 남긴다.
                        if waiting > 0, !shown {
                            // 단추의 아이콘을 가리지 않도록 모서리 밖으로 내고, 뒤가 비치는 옅은 칩으로 둔다.
                            Badge(String(waiting), tone: .accent).offset(x: Theme.Space.s, y: -Theme.Space.s)
                                .accessibilityHidden(true)
                        } else if selection != nil, !shown {
                            Circle().fill(accent.color).frame(width: Theme.Size.smallDot, height: Theme.Size.smallDot).padding(
                                Theme.Space.s
                            )
                            .accessibilityHidden(true)
                        }
                    }
                    .contentShape(.circle)
            }
            .buttonStyle(.pointing(.plain))
            .shortcut(front ? .toggleClaude : nil)
            .help(String(localized: shown ? .courseClaudeClose : .courseClaudeAsk))
            .accessibilityLabel(shown ? String(localized: .courseClaudeClose) : "Claude")
            .accessibilityValue(waiting > 0 && !shown ? String(localized: .claudeWaitingBadge(waiting)) : "")
        }
        .padding(Theme.Space.l)
        .animation(Theme.Motion.standard, value: shown)
    }

    // 손가락에는 44pt가 필요하다. 그 대부분을 패널 밖에 두어야 패널의 첫 글자와 입력 칸이 계속 누름을 받는다.
    var resizeHandle: some View {
        #if os(iOS)
        let reach: CGFloat = 44, inside = Theme.Space.s
        #else
        let reach = Theme.Space.s, inside = Theme.Space.s
        #endif
        return Color.clear.frame(width: reach).contentShape(.rect)
            .offset(x: inside - reach)
            #if os(macOS)
        .pointerStyle(.columnResize)
            #endif
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let base = dragBase ?? width
                        dragBase = base
                        width = min(640, max(300, base - drag.translation.width))
                    }
                    .onEnded { _ in dragBase = nil })
    }

    struct Target: Equatable {
        var course: UUID?
        var note: UUID?
        var alsoOpen: [UUID]
    }

    static func order(panes: TabPanes, folded: Set<Int>) -> [Int] {
        [panes.focus] + panes.ids.indices.filter { $0 != panes.focus && !folded.contains($0) }
    }

    static func target(panes: TabPanes, folded: Set<Int>, workspace: Workspace) -> Target {
        let order = order(panes: panes, folded: folded)
        let course = order.lazy.compactMap { panes.navigators[$0].current.course }.first { workspace.course($0) != nil }
        let notes = order.compactMap { i -> UUID? in
            let entry = panes.navigators[i].current
            return course != nil && entry.course == course && entry.link.kind == .note ? entry.link.id : nil
        }
        return Target(course: course, note: notes.first, alsoOpen: Array(notes.dropFirst()))
    }

    static func context(panes: TabPanes, folded: Set<Int>, workspace: Workspace) -> ContextItem? {
        ContextBuilder.panes(
            panes.ids.indices.map { i in
                let entry = panes.navigators[i].current
                return ContextBuilder.Pane(
                    address: entry.link.string,
                    shows: folded.contains(i) ? nil : workspace.paneMark(of: entry, trail: panes.trails[i]).title,
                    focused: i == panes.focus)
            })
    }
}

private struct PanelGlass: ViewModifier {
    let shown: Bool

    func body(content: Content) -> some View {
        if shown { content.floatingGlass() } else { content }
    }
}
