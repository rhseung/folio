import FolioActions
import FolioDomain
import Foundation

extension HistoryList: QueryOutput {
    func say(_ rows: [Row], _ r: Resolver) throws {
        var t = Table(
            header: [
                String(localized: .historyListHeaderDate), String(localized: .historyListHeaderChange),
                String(localized: .historyListHeaderSource),
                "ID",
            ], shrink: [1])
        for row in rows {
            let state = row.undone ? String(localized: .historyListUndone) : row.refusal
            t.rows.append([
                DateTimeText.text(row.at, from: r.ctx.now, time: true, settings: r.settings, calendar: r.ctx.calendar),
                row.title + (state.map { " (\($0))".styled(.dim) } ?? ""),
                [row.source.text, row.machine].compactMap(\.self).joined(separator: ", "), row.id.uuidString.styled(.dim),
            ])
        }
        t.print()
        footer(rows.count)
    }
}
