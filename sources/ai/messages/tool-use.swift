import FolioCore
import Foundation

public struct ToolUse: Sendable, Equatable {
    public var id: String
    public var name: String
    public var input: JSONValue
}
