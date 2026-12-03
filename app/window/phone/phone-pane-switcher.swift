#if os(iOS)
import FolioDomain
import SwiftUI

// iPhone은 칸을 하나만 펼친다. 열린 칸은 위 막대 가운데의 유리 캡슐에 아이콘으로 서고, 누르면 그 칸으로 바뀐다. 본문 위에
// 뜬 표식은 카드의 글을 가린다.
struct PhonePaneSwitcher: View {
    let workspace: Workspace
    let panes: TabPanes

    // 아이콘이 이보다 많으면 양 옆의 원 단추에 닿으므로 "3 / 6"과 목록으로 줄인다.
    static let iconLimit = 5

    var marks: [Crumb] {
        panes.ids.indices.map { workspace.paneMark(of: panes.navigators[$0].current, trail: panes.trails[$0]) }
    }

    var body: some View {
        if panes.count > 1 {
            let marks = marks
            HStack(spacing: 0) {
                if marks.count > Self.iconLimit { list(marks) } else { icons(marks) }
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .animation(Theme.Motion.quick, value: panes.focus)
        }
    }

    func icons(_ marks: [Crumb]) -> some View {
        // 칸이 하나일 때 막대의 제목이 열을 열었다. 캡슐이 제목 자리를 차지하므로 지금 칸을 다시 누르면 열을 연다.
        let column = panes.focusedTrail.column
        return ForEach(marks.indices, id: \.self) { i in
            let on = i == panes.focus
            Button {
                if on { column?.toggle() } else { panes.press(i) }
            } label: {
                HStack(spacing: Theme.Space.xxs) {
                    PlaceIcon(place: marks[i], tint: on ? Theme.Palette.onFill : nil)
                    if on, column != nil {
                        Image(systemName: "chevron.down").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.onFill)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, on && column != nil ? Theme.Space.s : 0)
                .frame(minWidth: Theme.Size.toolbarButton, minHeight: Theme.Size.toolbarButton)
                .background {
                    if on { Capsule().fill(marks[i].dot ?? Theme.Palette.chromeSelected).padding(Theme.Space.xxs) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pointing(.plain))
            .contextMenu { PaneMenu(panes: panes, index: i) }
            .accessibilityLabel(Text(on ? marks[i].title : String(localized: .panesExpand(marks[i].title))))
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    func list(_ marks: [Crumb]) -> some View {
        Menu {
            ForEach(marks.indices, id: \.self) { i in
                Button {
                    panes.press(i)
                } label: {
                    // 같은 회차의 노트와 카드처럼 제목이 같은 칸이 있어 아이콘으로 가른다.
                    if let symbol = marks[i].symbol { Label(marks[i].title, systemImage: symbol) } else { Text(marks[i].title) }
                }
            }
            if let column = panes.focusedTrail.column {
                Section {
                    Button(
                        ColumnSplit<EmptyView, EmptyView>.label(column.kind, shown: column.shown), systemImage: "sidebar.left",
                        action: column.toggle)
                }
            }
        } label: {
            Text(.panesPosition(panes.focus + 1, marks.count))
                .font(Theme.Typeface.bodyStrong).monospacedDigit().foregroundStyle(Theme.Palette.text)
                .padding(.horizontal, Theme.Space.m)
                .frame(height: Theme.Size.toolbarButton)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.pointing(.plain))
        .accessibilityLabel(Text(.panesSwitchList(marks.count)))
    }
}
#endif
