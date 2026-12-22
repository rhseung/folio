import FolioCore
import Foundation

// 모든 기기의 로그를 모은 변경 기록이다. 새것이 앞이다.
public struct History: Sendable, Equatable {
    // 이 기간이 지난 변경은 보이지도 되돌리지도 않는다. 로그의 줄은 지우지 않는다.
    public static let days = 30

    public var entries: [HistoryEntry]

    public init(entries: [HistoryEntry] = []) { self.entries = entries }

    // `changes`는 로그의 줄 그대로다. 되돌리기도 한 줄이고, 여기서 그 줄을 되돌린 변경의 `undoneAt`으로 옮긴다.
    public init(changes: [HistoryEntry], seen: [HistorySeenEvent], now: Date, calendar: Calendar) {
        let seen = Set(seen.flatMap(\.entries))
        let undone = Dictionary(keepingFirst: changes.compactMap { c in c.event.undoes.map { ($0, c.at) } })
        let since = calendar.date(byAdding: .day, value: -Self.days, to: now) ?? now
        entries = changes.filter { $0.event.undoes == nil && $0.at >= since }
            .map {
                HistoryEntry(id: $0.id, at: $0.at, device: $0.device, event: $0.event, undoneAt: undone[$0.id], seen: seen.contains($0.id))
            }
            .sorted { ($0.at, $0.id.uuidString) > ($1.at, $1.id.uuidString) }
    }

    public subscript(id: UUID) -> HistoryEntry? { entries.first { $0.id == id } }

    // 오늘 화면의 띠에 보일 것이다. 되돌린 것은 확인할 것이 없다.
    public var unseen: [HistoryEntry] { entries.filter { $0.event.source.isOutsideClaude && !$0.seen && $0.undoneAt == nil } }

    // 새것부터 날짜로 묶는다. 공부일이 아니라 달력 날짜다. 행이 시각을 함께 보이기 때문이다.
    public func byDay(calendar: Calendar) -> [(day: LocalDate, entries: [HistoryEntry])] {
        var out: [(day: LocalDate, entries: [HistoryEntry])] = []
        for entry in entries {
            let day = LocalDate(entry.at, in: calendar)
            if out.last?.day == day { out[out.count - 1].entries.append(entry) } else { out.append((day, [entry])) }
        }
        return out
    }
}
