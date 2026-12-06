import FolioDomain
import Foundation

public struct Message: Codable, Sendable, Equatable {
    public enum Role: String, Codable, Sendable { case user, assistant }
    public var role: Role
    public var content: [ContentBlock]

    public init(role: Role, content: [ContentBlock]) {
        self.role = role
        self.content = content
    }
}

extension Array where Element == Message {
    // 마지막 메시지의 마지막 블록에 캐시 지점을 찍은 사본이다. 다음 요청이 이 지점까지의 앞부분을 캐시에서 읽는다.
    public var cachedToEnd: [Message] {
        guard var last = self.last, let block = last.content.last else { return self }
        last.content[last.content.count - 1] = block.cached
        var copy = self
        copy[copy.count - 1] = last
        return copy
    }
}
