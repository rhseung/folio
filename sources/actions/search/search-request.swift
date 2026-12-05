import FolioDomain
import Foundation

public struct SearchRequest: Sendable {
    public var words: String
    public var kinds: Set<SearchKind>?
    public var courses: Set<UUID>?
    public var limit: Int

    public init(words: String, kinds: Set<SearchKind>?, courses: Set<UUID>?, limit: Int) {
        (self.words, self.kinds, self.courses, self.limit) = (words, kinds, courses, limit)
    }
}
