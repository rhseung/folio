import FolioActions
import FolioCore
import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class HistoryModel {
    let workspace: Workspace
    var pending: PendingAction?
    var opened: Row?
    private(set) var refusals: [UUID: String] = [:]

    init(workspace: Workspace) { self.workspace = workspace }

    struct Row: Identifiable, Hashable {
        let entry: HistoryEntry
        var id: UUID { entry.id }
        var title: String { entry.event.title }
        var course: UUID? { entry.event.course }
        var score: String? { entry.event.score }
        var undone: Bool { entry.undoneAt != nil }
    }

    struct Day: Identifiable {
        let id: LocalDate
        let title: String
        let rows: [Row]
    }

    static let shownToday = 3

    var days: [Day] {
        workspace.history.byDay(calendar: workspace.calendar).map { day, entries in
            Day(id: day, title: title(of: entries[0].at), rows: entries.map(Row.init))
        }
    }

    // 하루 경계가 아니라 자정으로 나눈다. 행이 시각을 함께 보이므로, 새벽 2시의 변경을 어제로 묶으면 시각과 어긋난다.
    private func title(of date: Date) -> String {
        let calendar = workspace.calendar
        if calendar.isDate(date, inSameDayAs: workspace.now) { return String(localized: .commonToday) }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: workspace.now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: .historyYesterday)
        }
        return CourseFile.day(date, calendar: calendar)
    }

    var subtitle: String { String(localized: .historySubtitle(History.days)) }

    // MARK: Today

    var unseen: [Row] { workspace.history.unseen.map(Row.init) }

    func shown(_ rows: [Row]) -> [Row] { Array(rows.prefix(Self.shownToday)) }

    func noticeTitle(_ rows: [Row]) -> String { String(localized: .historyNoticeTitle(rows.count)) }

    func markSeen() { workspace.run(HistorySeen(changes: unseen.map(\.id))) }

    // MARK: Rows

    // 되돌릴 수 있는지는 문서 전체를 견주는 일이라 그릴 때가 아니라 기록이나 문서가 바뀔 때 한 번 센다.
    var revision: Int { workspace.dataRevision }

    func check() { refusals = workspace.undoRefusals(workspace.history.entries.filter { $0.undoneAt == nil }) }

    func courseName(_ row: Row) -> String? { row.course.flatMap { workspace.course($0)?.title } }

    func time(_ row: Row) -> String { DateTimeText.clock(row.entry.at, calendar: workspace.calendar) }

    func detail(_ row: Row) -> String {
        [courseName(row), row.entry.event.place, time(row)].compactMap(\.self).joined(separator: ", ")
    }

    func refusal(_ row: Row) -> String? { row.undone ? nil : refusals[row.id] }

    func undo(_ row: Row) {
        pending = workspace.ask(HistoryUndo(change: row.id))
        opened = nil
    }

    // MARK: Detail

    func values(_ row: Row) -> [HistoryValue] { workspace.values(of: row.entry) }

    func when(_ row: Row) -> String { DateTimeText.date(row.entry.at, calendar: workspace.calendar) }

    // 지운 항목이면 열 곳이 없다.
    func target(_ row: Row) -> (link: AppLink, title: String)? {
        guard let link = row.entry.event.link, workspace.entry(for: link) != nil, let name = workspace.name(of: link) else { return nil }
        return (link, String(localized: .commonOpenNamed(name)))
    }
}
