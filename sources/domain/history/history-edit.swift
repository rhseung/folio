import FolioCore
import Foundation

// 문서에서 바뀐 자리 하나다. `path`는 문서의 맨 위에서 그 자리까지의 이름이고, ID를 가진 항목의 배열에서는 항목의 ID다.
public struct HistoryEdit: Codable, Hashable, Sendable {
    public var document: HistoryDocument
    public var path: [String]
    // 없던 자리면 `before`가, 없어진 자리면 `after`가 nil이다.
    public var before: JSONValue?
    public var after: JSONValue?
    // 배열에서 지워진 항목이 있던 순서다. 되돌릴 때 그 자리에 넣는다.
    public var index: Int?
    // 배열의 순서만 바뀌었다. `before`와 `after`는 항목 ID의 배열이다.
    public var reorders: Bool?

    public init(
        document: HistoryDocument, path: [String], before: JSONValue?, after: JSONValue?, index: Int? = nil, reorders: Bool? = nil
    ) {
        self.document = document
        self.path = path
        self.before = before
        self.after = after
        self.index = index
        self.reorders = reorders
    }

    // 값이 바뀐 칸의 이름이다. 항목이 통째로 생기거나 없어졌으면 nil이다.
    public var field: String? {
        guard reorders != true, let last = path.last, UUID(uuidString: last) == nil else { return nil }
        return last
    }

    // 가장 안쪽 항목의 ID다.
    public var item: UUID? { path.reversed().lazy.compactMap { UUID(uuidString: $0) }.first }
}
