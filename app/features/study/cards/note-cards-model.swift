import FolioActions
import FolioCore
import FolioDomain
import FolioMarkdown
import Foundation
import Observation

@MainActor @Observable
final class NoteCardsModel {
    // 카드가 놓인 면이다. 한 번 푼 카드는 칸을 다시 열어도 그 답과 함께 보인다(`recorded`). 이 칸에서 답하거나 무른 면은 `faces`에 둔다.
    enum Face: Equatable {
        case front
        case back
        // 참거짓 카드는 고른 답을, 객관식 카드는 고른 보기의 차례를 함께 든다.
        case answered(known: Bool, picked: Bool?, option: Int? = nil)

        var isAnswered: Bool { if case .answered = self { true } else { false } }
    }

    struct Group: Identifiable {
        var section: String?
        var title: String
        var cards: [CourseStudy.CardRecord]
        var progress: PlanProgress
        var id: String { section ?? "" }
    }

    let workspace: Workspace
    let courseId: UUID
    let noteId: UUID
    private(set) var outlineRead = LoadState<[NoteOutline.Entry]>()
    var outline: [NoteOutline.Entry] { outlineRead.value ?? [] }
    var loaded: Bool { outlineRead.value != nil }
    private(set) var faces: [UUID: Face] = [:]
    // 로그에 남은 답으로 연 면이다. 머리의 넘긴 수와 같은 카드만 든다(`NoteDeck.Group.answers`).
    private var recorded: [UUID: Face] = [:]
    // 절 묶음을 누르거나 카드에 답하면 그 절이 "이 절"이 된다. 정한 적이 없으면 아직 넘기지 않은 첫 카드의 절이다.
    private var focus: String??

    init(workspace: Workspace, courseId: UUID, noteId: UUID) {
        self.workspace = workspace
        self.courseId = courseId
        self.noteId = noteId
    }

    var course: LoadedCourse? { workspace.course(courseId) }
    private var study: CourseStudy? { workspace.study(of: courseId) }
    private var entry: NoteEntry? { course?.file.notes.first { $0.id == noteId } }

    var exists: Bool { entry != nil }
    var noteTitle: String { entry?.title ?? "" }
    // 넘긴 기록은 이 칸 밖(넘기기 시트, CLI, 다른 기기)에서도 바뀌므로 공부 기록이 바뀌어도 답한 면을 다시 읽는다.
    var changeKey: [Int] { [workspace.notesRevision, workspace.studyRevision] }

    // 절은 노트 파일의 제목에서 읽는다. 노트를 고치면 다시 읽는다. 파일은 main actor 밖에서 읽는다.
    func load() async {
        let target = course.flatMap { c in c.store.note(id: noteId, in: c.file).map { (c.store, $0) } }
        let read = outlineRead.start()
        let result = await LoadState<[NoteOutline.Entry]>.read {
            guard let (store, note) = target, note.format == .markdown, let text = try? store.read(note) else { return [] }
            return NoteOutline(text).entries
        }
        guard outlineRead.finish(result, of: read) else { return }
        loadAnswers()
    }

    // 참거짓 카드의 로그는 맞혔는지만 적으므로 고른 답은 카드의 답에서 되짚는다. 객관식 카드는 고른 보기를 로그에서 읽는다.
    private func loadAnswers() {
        var faces: [UUID: Face] = [:]
        for group in study?.noteDeck(noteId, sections: outline.map(\.anchor)).groups ?? [] {
            for record in group.cards {
                let card = record.card
                guard let known = group.answers[card.id] else { continue }
                let picked = card.kind == .trueFalse ? card.answer.map { known ? $0 : !$0 } : nil
                let option = card.kind == .choice ? group.picks[card.id] ?? (known ? card.correct : nil) : nil
                faces[card.id] = .answered(known: known, picked: picked, option: option)
            }
        }
        recorded = faces
        // 이 칸에서 답한 면 가운데 로그에서 읽은 것은 버린다. 다른 곳에서 무른 답이 답한 채로 남지 않게 하려는 것이다.
        // 로그에 없는 답은 남긴다. 아직 시작하지 않은 공부 기간을 따르는 칸은 오늘 답을 세지 않아 로그에서 읽히지 않는다.
        self.faces = self.faces.filter { !$0.value.isAnswered || faces[$0.key] == nil }
    }

    // MARK: The deck

    var groups: [Group] {
        (study?.noteDeck(noteId, sections: outline.map(\.anchor)).groups ?? []).map { group in
            let title = group.section.flatMap { anchor in outline.first { $0.anchor == anchor }?.title }
            return Group(
                section: group.section, title: title ?? String(localized: .noteCardsWholeNote), cards: group.cards, progress: group.progress
            )
        }
    }

    // 고르거나 답한 절이 없어진 뒤에도(절 제목을 고쳤다) 묶음 하나를 가리키도록 지금 묶음에서 찾는다.
    func focused(in groups: [Group]) -> Group? {
        if let focus, let group = groups.first(where: { $0.section == focus }) { return group }
        return groups.first { !$0.progress.isDone } ?? groups.first
    }

    // 키가 누르는 카드다. "이 절"에서 시작해 이번에 답하지 않은 카드를 차례로 본다.
    func current(in groups: [Group]) -> UUID? {
        guard let focused = focused(in: groups), let start = groups.firstIndex(where: { $0.id == focused.id }) else { return nil }
        let ordered = (groups[start...] + groups[..<start]).flatMap(\.cards)
        return ordered.first { !face(of: $0.card).isAnswered }?.card.id
    }

    // 절마다의 진행은 묶음의 머리가 보이므로 머리글은 노트 전체만 적는다.
    func subtitle(_ groups: [Group]) -> String {
        String(localized: .noteCardsGroupProgress(groups.reduce(0) { $0 + $1.progress.done }, groups.reduce(0) { $0 + $1.progress.total }))
    }

    func note(_ group: Group) -> String { String(localized: .noteCardsGroupProgress(group.progress.done, group.progress.total)) }

    // 절 묶음을 누르면 여는 노트의 그 절이다. 절을 찾지 못한 카드의 묶음은 노트의 처음을 연다.
    func link(to group: Group) -> AppLink { AppLink(.note, noteId, anchor: group.section.map { .heading($0) }) }

    func choose(_ group: Group) { focus = .some(group.section) }

    // 카드를 누르면 여는 자리다. 카드를 만든 노트 블록이고, 블록이 없으면 카드를 이은 절이다. 그 카드의 절이 "이 절"이 된다.
    func source(of card: StudyCard) -> AppLink? {
        focus = .some(section(of: card))
        return workspace.sourceLink(of: card, in: courseId)
    }

    // MARK: A card

    func face(of card: StudyCard) -> Face { faces[card.id] ?? recorded[card.id] ?? .front }

    func reveal(_ card: StudyCard) {
        guard card.kind == .flip, face(of: card) == .front else { return }
        faces[card.id] = .back
        focus = .some(section(of: card))
    }

    func mark(_ card: StudyCard, known: Bool) {
        guard card.kind == .flip, face(of: card) == .back,
            workspace.run(CardFlip(course: courseId, unit: card.unitId, card: card.id, known: known)) != nil
        else { return }
        faces[card.id] = .answered(known: known, picked: nil)
        focus = .some(section(of: card))
    }

    func pick(_ card: StudyCard, answer: Bool) {
        guard card.kind == .trueFalse, !face(of: card).isAnswered,
            workspace.run(CardFlip(course: courseId, unit: card.unitId, card: card.id, answer: answer)) != nil
        else { return }
        faces[card.id] = .answered(known: card.knows(picking: answer), picked: answer)
        focus = .some(section(of: card))
    }

    func choose(_ card: StudyCard, option: Int) {
        guard card.kind == .choice, !face(of: card).isAnswered,
            workspace.run(CardFlip(course: courseId, unit: card.unitId, card: card.id, pick: option + 1)) != nil
        else { return }
        faces[card.id] = .answered(known: card.knows(option: option), picked: nil, option: option)
        focus = .some(section(of: card))
    }

    // 답한 카드는 무르기를 보인다. 무를 수 있는 것은 오늘 넘긴 가장 최근 답 하나다(`CardFlips`).
    func canUndo(_ record: CourseStudy.CardRecord) -> Bool { face(of: record.card).isAnswered && record.undoable }

    // 답을 무르고 답하기 전 면으로 돌아간다. 앞뒤 카드는 답을 떠올려 본 뒤의 면이고 참거짓 카드는 문장만 보이는 면이다.
    func undo(_ card: StudyCard) {
        guard face(of: card).isAnswered, workspace.run(CardUnflip(course: courseId, unit: card.unitId, card: card.id)) != nil
        else { return }
        faces[card.id] = card.kind == .flip ? .back : .front
        focus = .some(section(of: card))
    }

    // 화면 확인의 요청을 따른다. 답한 모습은 앞뒤 카드를 앎으로, 참거짓 카드를 참으로, 객관식 카드를 첫 보기로 답해 맞힌 카드와
    // 틀린 카드를 함께 보인다.
    func show(_ show: ScreenRequest.CardsShow) {
        for record in study?.cards(ofNote: noteId) ?? [] {
            let card = record.card
            switch card.kind {
            case .flip:
                reveal(card)
                if show == .answered { mark(card, known: true) }
            case .trueFalse:
                if show == .answered { pick(card, answer: true) }
            case .choice:
                if show == .answered { choose(card, option: 0) }
            }
        }
    }

    // 절을 찾지 못하는 카드는 노트 전체의 묶음에 있다.
    private func section(of card: StudyCard) -> String? {
        card.noteSection.flatMap { anchor in outline.contains { $0.anchor == anchor } ? anchor : nil }
    }

    // MARK: Adding

    // 카드는 단원의 파일에 두므로 노트에 이은 단원이 있어야 한다. 단원에 잇지 않은 노트는 과목의 첫 단원에 둔다.
    var unit: UUID? {
        guard let file = course?.file else { return nil }
        let linked = entry?.unitIds.first { id in file.units.contains { $0.id == id } }
        return linked ?? UnitTree.outline(file.units).first?.unit.id
    }

    func draft(in groups: [Group]) -> CardDraft? {
        guard let unit else { return nil }
        return CardDraft(unitId: unit, note: noteId, section: focused(in: groups)?.section)
    }
}
