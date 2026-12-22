import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "history undo", "변경 기록 하나를 되돌리기", discussion: "그 뒤에 같은 값을 고쳤으면 덮어쓰지 않고 멈춘다. 다른 변경을 먼저 되돌리지 않아도 된다.",
    done: "변경을 되돌렸습니다",
    examples: ["folio history undo 6A1F0C2E-3B4D-4E5F-8A9B-0C1D2E3F4A5B --dry-run"], phrases: ["실행 취소", "방금 바꾼 것 되돌려", "변경 취소"])
public struct HistoryUndo {
    /// 변경 기록의 ID
    @Arg var change: HistoryEntry.ID

    public func run(_ ctx: ActionContext) throws {
        guard let entry = try ctx.history()[change] else {
            throw ActionError.notFound(String(localized: .errorHistoryNotFound(History.days)))
        }
        if let reason = entry.fixedRefusal { throw ActionError.rule(reason) }
        ctx.undoing = entry.id
        var documents: [HistoryDocument] = []
        for edit in entry.event.edits where !documents.contains(edit.document) { documents.append(edit.document) }
        do {
            for document in documents { try ctx.revert(entry.event.edits.filter { $0.document == document }, in: document) }
        } catch let conflict as HistoryRevert.Conflict {
            throw ActionError.conflict(conflict.explained(command: entry.event.command))
        }
    }
}
