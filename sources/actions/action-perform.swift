import FolioCore
import FolioDomain
import FolioStorage
import Foundation

extension ActionContext {
    // 액션을 실행하고 바뀐 문서의 이전 값과 이후 값을 변경 기록에 남긴다. 사용자나 Claude가 시킨 실행은 모두 이것을 거친다.
    public func perform<A: Action>(_ action: A) throws {
        // 지우는 액션은 실행한 뒤에 이름을 찾지 못하고, 만드는 액션은 실행하기 전에 찾지 못한다.
        let title = source == nil || A.spec.effect == .creates ? nil : A.spec.render(A.spec.done, action, ctx: self)
        // 도중에 실패해도 그 전에 저장한 문서는 바뀐 채로 남으므로 기록한다.
        defer { recordHistory(A.command, title ?? A.spec.render(A.spec.done, action, ctx: self)) }
        try action.run(self)
    }

    private func recordHistory(_ command: String, _ title: @autoclosure () -> String) {
        guard let source, !dryRun, !touched.isEmpty else { return }
        let edits = touched.flatMap { t -> [HistoryEdit] in
            guard let before = try? Self.json(t.before), let after = try? Self.json(t.after) else { return [] }
            return HistoryDiff.edits(from: before, to: after, in: t.document)
        }
        touched = []
        guard !edits.isEmpty else { return }
        let event = HistoryEvent(
            command: command, title: Korean.withParticles(title()), source: source, machine: machine,
            course: edits.lazy.compactMap(\.document.course).first,
            edits: edits, files: wroteFiles ? true : nil, undoes: undoing)
        // 문서는 이미 저장했다. 기록을 남기지 못했다고 실패로 알리면 사용자가 같은 변경을 다시 하게 된다.
        if let line = try? gist.log.append(event, device: device, at: now) { logged.append(line) }
    }

    // 파일에 쓰는 것과 같은 모양의 JSON이다.
    static func json(_ value: any Encodable) throws -> JSONValue { try JSONValue(json: JSONEncoder.folio.encode(value)) }

    // 기록한 변경을 지금 문서에서 되돌려 저장한다. 되돌린 결과도 다른 저장처럼 모델의 규칙으로 검사한다.
    func revert(_ edits: [HistoryEdit], in document: HistoryDocument) throws {
        func reverted<M: Codable>(_ model: inout M) throws {
            model = try JSONDecoder.folio.decode(M.self, from: JSONEncoder.folio.encode(HistoryRevert.apply(edits, to: Self.json(model))))
        }
        switch (document.kind, document.course, document.unit) {
        case (.course, let course?, _): try edit(course) { try reverted(&$0) }
        case (.cards, let course?, let unit?):
            try editCards(course, unit: unit) { cards in
                var file = CardFile(unitId: unit, cards: cards)
                try reverted(&file)
                cards = file.cards
            }
        case (.transcript, _, _): try editTranscript { try reverted(&$0) }
        case (.catalog, _, _): try editCatalog { try reverted(&$0) }
        case (.settings, _, _): try editSettings { try reverted(&$0) }
        case (.course, nil, _), (.cards, _, _): throw ActionError.rule(String(localized: .errorHistoryNoDocument))
        }
    }

    public func history() throws -> History { try gist.history(now: now, calendar: calendar) }
}
