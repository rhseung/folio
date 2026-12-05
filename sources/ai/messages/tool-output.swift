import Foundation

public struct ToolOutput: Sendable, Equatable {
    public var content: [ContentBlock]
    public var isError: Bool

    public init(_ content: [ContentBlock], isError: Bool = false) {
        self.content = content
        self.isError = isError
    }

    public static func failure(_ text: String) -> ToolOutput { ToolOutput([.text(text)], isError: true) }
}
