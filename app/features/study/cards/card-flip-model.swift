import FolioActions
import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class CardFlipModel {
    let workspace: Workspace
    let courseId: UUID
    let unitId: UUID?
    // 넘기는 동안 덱 순서를 고정한다. 기록할 때마다 상태가 바뀌어 순서를 다시 정하면 같은 카드가 또 나오기 때문이다.
    private(set) var deck: [StudyCard]
    var index = 0
    var flipped = false
    // 참거짓 카드에서 고른 답과 객관식 카드에서 고른 보기다. 고르면 답과 이유를 보이고 다음 카드로 넘어가기를 기다린다.
    private(set) var picked: Bool?
    private(set) var option: Int?

    var hasPicked: Bool { picked != nil || option != nil }
    // 이번에 답한 카드와 그 결과다. 무르기는 가장 최근 답부터 되돌린다.
    private(set) var answered: [(id: UUID, known: Bool)] = []

    var known: [UUID] { answered.filter(\.known).map(\.id) }
    var unknown: [UUID] { answered.filter { !$0.known }.map(\.id) }

    init(workspace: Workspace, courseId: UUID, unitId: UUID?, scope: [UUID]? = nil) {
        self.workspace = workspace
        self.courseId = courseId
        self.unitId = unitId
        let study = workspace.study(of: courseId)
        deck = (scope.map { study?.flipDeck(scope: $0) } ?? study?.flipDeck(unit: unitId))?.map(\.card) ?? []
    }

    var title: String {
        let unit = unitId.flatMap { id in workspace.course(courseId)?.file.units.first { $0.id == id }?.title }
        return unit ?? String(localized: .cardsFlipTitle)
    }

    var current: StudyCard? { deck.indices.contains(index) ? deck[index] : nil }
    var isDone: Bool { !deck.isEmpty && index >= deck.count }
    var progress: String { String(localized: .cardsFlipProgress(min(index + 1, deck.count), deck.count)) }
    var resultLine: String { String(localized: .cardsFlipResult(known.count, unknown.count)) }

    func flip() { flipped.toggle() }

    // 지금 카드의 출처로 가는 노트 링크다. 노트에 잇지 않았거나 그 노트를 지운 카드에는 없다.
    var hasSource: Bool { current.map { workspace.course(courseId)?.file.hasSource($0) ?? false } ?? false }
    var source: AppLink? { current.flatMap { workspace.sourceLink(of: $0, in: courseId) } }

    func mark(known isKnown: Bool) {
        guard let card = current, card.kind == .flip else { return }
        workspace.run(CardFlip(course: courseId, unit: card.unitId, card: card.id, known: isKnown))
        answered.append((card.id, isKnown))
        next()
    }

    // 참거짓 카드는 뒤집지 않고 답을 고른다. 맞히면 앎, 틀리면 모름으로 센다.
    func pick(_ answer: Bool) {
        guard let card = current, card.kind == .trueFalse, picked == nil else { return }
        workspace.run(CardFlip(course: courseId, unit: card.unitId, card: card.id, answer: answer))
        answered.append((card.id, card.knows(picking: answer)))
        picked = answer
    }

    func choose(_ option: Int) {
        guard let card = current, card.kind == .choice, !hasPicked,
            workspace.run(CardFlip(course: courseId, unit: card.unitId, card: card.id, pick: option + 1)) != nil
        else { return }
        answered.append((card.id, card.knows(option: option)))
        self.option = option
    }

    // 무를 답은 방금 답한 카드 하나다. 고르는 카드는 답을 보인 채 머무는 지금 카드이고, 앞뒤 카드는 답하자마자 넘어간 앞 카드다.
    private var lastAnswered: StudyCard? {
        let card = hasPicked ? current : deck.indices.contains(index - 1) ? deck[index - 1] : nil
        return card?.id == answered.last?.id ? card : nil
    }

    var canUndo: Bool {
        guard let card = lastAnswered else { return false }
        return workspace.study(of: courseId)?.cards[card.id]?.undoable == true
    }

    // 답을 무르고 그 카드의 답하기 전 면으로 돌아간다. 앞뒤 카드는 답을 떠올려 본 뒤의 면이고 참거짓 카드는 문장만 보이는 면이다.
    func undo() {
        guard let card = lastAnswered, workspace.run(CardUnflip(course: courseId, unit: card.unitId, card: card.id)) != nil else { return }
        answered.removeLast()
        if !hasPicked { index -= 1 }
        picked = nil
        option = nil
        flipped = card.kind == .flip
    }

    func next() {
        index += 1
        flipped = false
        picked = nil
        option = nil
    }

    // 화면 확인의 요청을 따른다. 답한 모습은 참거짓 카드가 나올 때까지 앞뒤 카드를 넘기고 그 카드에 답한다.
    func show(_ show: ScreenRequest.CardsShow) {
        switch show {
        case .flipped:
            if current?.kind == .flip { flipped = true }
        case .answered:
            while current?.kind == .flip { mark(known: true) }
            pick(true)
        }
    }

    func againUnknown() {
        let again = Set(unknown)
        deck = deck.filter { again.contains($0.id) }
        answered = []
        index = 0
        flipped = false
        picked = nil
        option = nil
    }
}
