import FolioCore
import Foundation

public struct HistoryEntry: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var at: Date
    public var device: DeviceID
    public var event: HistoryEvent
    // 되돌린 때다.
    public var undoneAt: Date?
    public var seen: Bool

    public init(id: UUID, at: Date, device: DeviceID, event: HistoryEvent, undoneAt: Date? = nil, seen: Bool = false) {
        self.id = id
        self.at = at
        self.device = device
        self.event = event
        self.undoneAt = undoneAt
        self.seen = seen
    }
}
