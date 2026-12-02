import FolioDomain
import SwiftUI

// 시트 안에서는 메뉴의 행을 카드의 행으로 펼친다. 되돌릴 수 없는 행은 따로 선 카드다.
struct ItemMenuCard<Source: ItemMenuSource>: View {
    let source: Source
    let hides: (Source.Command) -> Bool
    let close: () -> Void

    var body: some View {
        let rows = source.commands.filter { !hides($0) }.map(source.row)
        let plain = rows.filter { $0.role != .destructive }
        if !plain.isEmpty {
            Card { ForEach(plain) { row in item(row, last: row.id == plain.last?.id) } }
        }
        ForEach(rows.filter { $0.role == .destructive }) { row in
            Card { item(row, last: true) }
        }
    }

    @ViewBuilder func item(_ row: MenuRow, last: Bool) -> some View {
        Group {
            switch row.kind {
            case .action(let action), .open(_, _, let action):
                Button {
                    action()
                    close()
                } label: {
                    label(row, last: last)
                }
                .buttonStyle(.pointing(.plain))
            case .check(let on, let set):
                Button {
                    set(!on)
                } label: {
                    label(row, last: last)
                }
                .buttonStyle(.pointing(.plain))
            case .submenu(let leaves):
                Menu {
                    ForEach(leaves) { leaf in
                        Button(leaf.title, systemImage: leaf.symbol) {
                            leaf.action()
                            close()
                        }
                    }
                } label: {
                    label(row, last: last)
                }
                .menuButton(indicator: .hidden)
            case .share(let link, let course):
                CardRow(last: last) { ShareMenu(link: link, course: course) }
            }
        }
        .disabled(row.disabled)
    }

    func label(_ row: MenuRow, last: Bool) -> some View {
        CardRow(last: last) {
            if row.role == .destructive {
                Text(row.title).foregroundStyle(Theme.Palette.danger).frame(maxWidth: .infinity)
            } else {
                LineIcon(symbol: row.symbol).foregroundStyle(Theme.Palette.chromeIcon).frame(width: Theme.Space.xl)
                Text(row.title)
                Spacer(minLength: Theme.Space.s)
            }
        }
        .contentShape(.rect)
    }
}
