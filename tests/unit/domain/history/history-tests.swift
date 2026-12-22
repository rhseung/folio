import FolioCore
import Foundation
import Testing

@testable import FolioDomain

@Suite("Change history")
struct HistoryTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .gmt
        return c
    }()
    let now = Date(timeIntervalSince1970: 1_792_576_800)  // 2026-10-21 10:00 UTC
    let device = UUID()

    private func change(_ id: UUID, _ at: Date, _ source: HistorySource = .remote, undoes: UUID? = nil)
        -> HistoryEntry
    {
        let event = HistoryEvent(command: "score add", title: "점수", source: source, edits: [], undoes: undoes)
        return HistoryEntry(id: id, at: at, device: device, event: event)
    }

    @Test("an undo marks its change instead of adding a row")
    func undone() {
        let id = UUID()
        let history = History(
            changes: [change(id, now.addingTimeInterval(-60)), change(UUID(), now, .app, undoes: id)], seen: [], now: now,
            calendar: calendar)
        #expect(history.entries.map(\.id) == [id])
        #expect(history[id]?.undoneAt == now)
        #expect(history.unseen.isEmpty)
    }

    @Test("thirty days are kept, the edge included")
    func age() throws {
        let edge = try #require(calendar.date(byAdding: .day, value: -30, to: now))
        let (kept, old) = (UUID(), UUID())
        let history = History(
            changes: [change(kept, edge), change(old, edge.addingTimeInterval(-1))], seen: [], now: now, calendar: calendar)
        #expect(history.entries.map(\.id) == [kept])
    }

    @Test("only Claude outside the app waits to be seen, until any device saw it")
    func unseen() {
        let (remote, mcp, seen) = (UUID(), UUID(), UUID())
        let history = History(
            changes: [
                change(remote, now), change(mcp, now.addingTimeInterval(-1), .mcp), change(seen, now), change(UUID(), now, .app),
                change(UUID(), now, .panel), change(UUID(), now, .cli),
            ], seen: [HistorySeenEvent(entries: [seen])], now: now, calendar: calendar)
        #expect(history.unseen.map(\.id) == [remote, mcp])
    }

    @Test("rows are grouped by calendar day, newest first")
    func days() {
        let midnight = calendar.startOfDay(for: now)
        let history = History(
            changes: [change(UUID(), midnight.addingTimeInterval(-1)), change(UUID(), midnight), change(UUID(), now)], seen: [], now: now,
            calendar: calendar)
        #expect(history.byDay(calendar: calendar).map { ($0.day.description) } == ["2026-10-21", "2026-10-20"])
        #expect(history.byDay(calendar: calendar).map(\.entries.count) == [2, 1])
    }
}
