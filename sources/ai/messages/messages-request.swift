import FolioDomain
import Foundation

public struct MessagesRequest: Encodable, Sendable, Equatable {
    public var model: String
    public var max_tokens: Int
    public var system: [ContentBlock]?
    public var messages: [Message]
    public var output_config: OutputConfig?
    public var fallbacks: String?
    public var tools: [ToolDefinition]?
    public var stream: Bool?

    var betas: [String] { fallbacks == nil ? [] : [ClaudeAPI.fallbackBeta] }

    // API는 한 요청에 캐시 지점을 네 개까지 받고, 넘으면 요청을 거절한다.
    static let cacheLimit = 4

    var cachePoints: Int {
        (tools ?? []).filter { $0.cacheControl != nil }.count + (system ?? []).filter(\.isCached).count
            + messages.flatMap(\.content).filter(\.isCached).count
    }
}
