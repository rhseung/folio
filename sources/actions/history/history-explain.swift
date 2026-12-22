import FolioCore
import FolioDomain
import Foundation

extension HistoryEntry {
    // 지금 문서를 보지 않아도 아는, 되돌릴 수 없는 이유다.
    public var fixedRefusal: String? {
        if undoneAt != nil { return String(localized: .errorHistoryUndone) }
        if event.files == true { return String(localized: .errorHistoryFiles) }
        return nil
    }
}

extension HistoryRevert.Conflict {
    // 어느 값을 그 뒤에 고쳤는지 알린다. 지금 값은 넣지 않는다. 성적을 숨긴 화면에도 이 문구가 보이기 때문이다.
    public func explained(command: String) -> String {
        guard let field = edit.field else {
            return String(localized: current == nil ? .errorHistoryItemGone : .errorHistoryItemChanged)
        }
        return String(localized: .errorHistoryFieldChanged(HistoryLabel.of(field, command: command)))
    }
}
