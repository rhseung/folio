import FolioDomain
import Foundation

// 이전 값과 이후 값은 넣지 않는다. 성적의 변경도 있는데, 이 목록은 성적 잠금을 풀지 않고 읽기 때문이다.
@Query(
    "history list", "최근 30일의 변경 기록. 새것부터", examples: ["folio history list", "folio history list --limit 5 --json"],
    phrases: ["변경 기록", "최근에 바꾼 것", "Claude가 바꾼 것"])
public struct HistoryList {
    /// 보일 개수
    public var limit: Int = 20
    /// 앱 밖의 Claude가 바꾼 것만
    public var claude: Bool = false

    public struct Row: Codable, Sendable, Equatable {
        public var id: UUID
        public var at: Date
        public var title: String
        public var course: String?
        public var source: HistorySource
        public var machine: String?
        public var undone: Bool
        // 되돌릴 수 없는 이유다. 되돌릴 수 있으면 없다.
        public var refusal: String?
    }

    public func read(_ ctx: ReadContext) throws -> [Row] {
        let history = try ctx.history()
        let entries = history.entries.filter { !claude || $0.event.source.isOutsideClaude }.prefix(max(0, limit))
        let refusals = ctx.refusals(of: Array(entries))
        return entries.map { e in
            Row(
                id: e.id, at: e.at, title: e.event.title, course: e.event.course.flatMap(ctx.name(of:)), source: e.event.source,
                machine: e.event.machine, undone: e.undoneAt != nil, refusal: e.undoneAt == nil ? refusals[e.id] : nil)
        }
    }
}
