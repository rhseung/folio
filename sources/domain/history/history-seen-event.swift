import FolioCore
import Foundation

// 오늘 화면의 띠에서 확인한 기록이다. 한 기기에서 확인하면 모든 기기의 띠에서 사라진다.
public struct HistorySeenEvent: LogEvent, Equatable {
    public static let type = "change_seen"
    public var entries: [UUID]

    public init(entries: [UUID]) { self.entries = entries }
}
