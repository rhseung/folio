import FolioCore
import FolioDomain
import Foundation

extension ReadContext {
    public func history() throws -> History { try base.history() }

    // 문서의 지금 값이다. 과목이나 파일이 없어졌으면 nil이다.
    func json(_ document: HistoryDocument) -> JSONValue? {
        let model: (any Encodable)? =
            switch document.kind {
            case .course: document.course.flatMap { try? file($0) }
            case .cards: document.course.flatMap { c in document.unit.flatMap { try? store(c).loadCards(unit: $0).model } }
            case .transcript: try? transcript()
            case .catalog: try? catalog()
            case .settings: try? settings()
            }
        return model.flatMap { try? ActionContext.json($0) }
    }

    // 목록의 행마다 지금 되돌릴 수 있는지 본다. 문서는 한 번씩만 JSON으로 바꾼다. 모델의 규칙은 되돌릴 때 검사한다.
    public func refusals(of entries: [HistoryEntry]) -> [UUID: String] {
        var documents: [HistoryDocument: JSONValue] = [:]
        func json(_ document: HistoryDocument) -> JSONValue? {
            if let known = documents[document] { return known }
            documents[document] = self.json(document)
            return documents[document]
        }
        var out: [UUID: String] = [:]
        for entry in entries {
            if let fixed = entry.fixedRefusal { out[entry.id] = fixed; continue }
            do {
                for edit in entry.event.edits {
                    guard let value = json(edit.document) else {
                        out[entry.id] = String(localized: .errorHistoryNoDocument)
                        break
                    }
                    _ = try HistoryRevert.apply([edit], to: value)
                }
            } catch let conflict as HistoryRevert.Conflict {
                out[entry.id] = conflict.explained(command: entry.event.command)
            } catch {
                out[entry.id] = ErrorReason(error).text
            }
        }
        return out
    }
}
