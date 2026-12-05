#if os(iOS)
import FolioDomain
import FolioIndex
import SwiftUI

struct PhoneSearch: View {
    @State private var model: SearchModel
    @FocusState private var focused: Bool
    let close: () -> Void
    let choose: (AppLink, UUID) -> Void

    init(workspace: Workspace, close: @escaping () -> Void, choose: @escaping (AppLink, UUID) -> Void) {
        _model = State(initialValue: SearchModel(workspace: workspace))
        self.close = close
        self.choose = choose
    }

    var body: some View {
        let groups = model.groups
        Page {
            PageHeader(title: String(localized: .commonSearch), subtitle: model.indexingText)
            if model.typed {
                kinds
                if groups.isEmpty, model.index != nil, !model.finding { EmptyLine(model.emptyMessage) }
                ForEach(groups, id: \.kind) { group in
                    Block(title: group.kind.label, note: "\(group.hits.count + group.more)") {
                        if group.more > 0 {
                            Button(.searchMore(group.kind.label, group.more)) { model.kind = group.kind }.buttonStyle(.ghost)
                        }
                    } content: {
                        Card {
                            ForEach(group.hits, id: \.self) { row($0, last: $0 == group.hits.last) }
                        }
                    }
                }
            }
        }
        .environment(\.phoneShell, true)
        .environment(\.pageGutter, Theme.Space.l)
        .environment(\.keyboardBar, false)
        .safeAreaBar(edge: .bottom, spacing: 0) { field }
        .background(Theme.Palette.page.ignoresSafeArea())
        .onChange(of: model.query) { model.refresh() }
        .onChange(of: model.kind) { model.refresh() }
        .task { await model.start() }
        .task {
            // 탭이 바뀌는 동안 준 포커스는 사라진다.
            try? await Task.sleep(for: .milliseconds(300))
            focused = true
        }
    }

    var field: some View {
        HStack(spacing: Theme.Space.s) {
            GlassSearchField(prompt: String(localized: .searchPrompt), text: $model.query, focus: $focused)
            Button(.commonClose, systemImage: "xmark") {
                focused = false
                close()
            }
            .buttonStyle(.glassCircle)
        }
        .font(Theme.Typeface.body)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
    }

    var kinds: some View {
        ScrollView(.horizontal) {
            SegmentedControl(
                selection: $model.kind,
                options: [(SearchKind?.none, String(localized: .searchKindAll))] + SearchKind.allCases.map { (Optional($0), $0.label) })
        }
        .scrollIndicators(.never)
        .scrollClipDisabled()
    }

    func row(_ hit: SearchHit, last: Bool) -> some View {
        CardRow(last: last) {
            LineIcon(symbol: hit.item.kind.symbol).foregroundStyle(model.accent(hit))
            RowTitle(title: SearchModel.math(hit.item.title), detail: hit.snippet.map { SearchModel.math(SearchModel.plain($0)) })
            Spacer(minLength: Theme.Space.s)
            Text(model.courseTitle(hit)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
        }
        .opens { choose(AppLink(hit.item), hit.item.courseId) }
    }
}
#endif
