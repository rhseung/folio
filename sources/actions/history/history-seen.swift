import FolioDomain
import Foundation

@Action("history seen", "변경 기록을 확인한 것으로 표시하기. 오늘 화면의 띠에서 사라진다", effect: .logs, done: "변경 기록 {changes}을(를) 확인했습니다")
public struct HistorySeen {
    /// 변경 기록의 ID
    @Arg var changes: [HistoryEntry.ID]

    public func run(_ ctx: ActionContext) throws {
        let known = Set(try ctx.history().entries.filter { !$0.seen }.map(\.id))
        let new = changes.filter(known.contains)
        if !new.isEmpty { try ctx.log(HistorySeenEvent(entries: new)) }
    }
}
