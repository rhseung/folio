import FolioActions
import FolioDomain
import Foundation
import Testing

@testable import Folio

// 정리 노트에 절 둘을 두고 절마다 카드를 잇는다. 노트 옆 카드 칸은 절 순서대로 묶어 쌓고 자리에서 답한다.
@MainActor
struct NoteCardsModelTests {
    struct Made {
        let workspace: Workspace
        let note: UUID
        let unit: UUID
        let cards: [StudyCard]
    }

    func made() throws -> Made {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        let body = "# Hall의 정리\n\n## 용어\n\n이웃 집합\n\n## 정리와 증명\n\n> [!theorem] Hall\n> 조건\n"
        let note = try #require(
            workspace.run(NoteAdd(course: graphTheory, title: "기말 02 Hall의 정리", kind: .unit, body: body, units: [unit]))?.made)
        func card(_ front: String, _ section: String?, answer: Bool? = nil) -> StudyCard {
            var card = StudyCard(
                device: workspace.device, at: .now, unitId: unit, kind: answer == nil ? .flip : .trueFalse, front: front, back: "뒤",
                answer: answer)
            card.noteSection = section
            return card
        }
        let cards = [
            card("Hall의 조건", "정리와 증명"), card("이웃 집합", "용어"), card("정규 이분 그래프에는 완전 매칭이 있다.", "정리와 증명", answer: true),
            card("없어진 절의 카드", "보기"),
        ]
        workspace.run(CardSave(course: graphTheory, cards: cards, note: note))
        return Made(workspace: workspace, note: note, unit: unit, cards: cards)
    }

    @Test func cardsAreGroupedBySectionAndTheFirstUnreadSectionIsInFocus() async throws {
        let m = try made()
        let model = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await model.load()
        let groups = model.groups
        #expect(model.exists && model.noteTitle == "기말 02 Hall의 정리" && model.unit == m.unit)
        #expect(groups.map(\.title) == ["용어", "정리와 증명", "노트 전체"])
        #expect(groups.map { $0.cards.map(\.card.id) } == [[m.cards[1].id], [m.cards[0].id, m.cards[2].id], [m.cards[3].id]])
        #expect(model.subtitle(groups) == "0/4" && model.note(groups[1]) == "0/2")
        #expect(model.focused(in: groups)?.section == "용어" && model.current(in: groups) == m.cards[1].id)
        #expect(model.link(to: groups[1]) == AppLink(.note, m.note, anchor: .heading("정리와 증명")))
        #expect(model.link(to: groups[2]) == AppLink(.note, m.note))

        // 절 묶음을 고르면 그 절이 "이 절"이고 키는 그 절의 첫 카드를 누른다.
        model.choose(groups[1])
        #expect(model.focused(in: groups)?.section == "정리와 증명" && model.current(in: groups) == m.cards[0].id)
        // 새 카드는 보던 절에 잇는다.
        let draft = try #require(model.draft(in: groups))
        #expect(draft.noteId == m.note && draft.noteSection == "정리와 증명" && draft.unitId == m.unit && draft.source == .manual)
    }

    @Test func aSectionReadBeforeTheScreenOpensIsNotInFocus() async throws {
        let m = try made()
        m.workspace.run(CardFlip(course: graphTheory, unit: m.unit, card: m.cards[1].id, known: true))
        let model = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await model.load()
        let groups = model.groups
        // 용어 절은 다 넘겼으므로 넘기지 않은 카드가 남은 첫 절이 "이 절"이다. 묶음의 진행과 같은 값으로 고른다.
        #expect(model.focused(in: groups)?.section == "정리와 증명" && model.subtitle(groups) == "1/4")
        #expect(model.current(in: groups) == m.cards[0].id)
    }

    @Test func aFlipCardIsRevealedThenMarkedAndATrueFalseCardIsPicked() async throws {
        let m = try made()
        let model = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await model.load()
        let (flip, claim) = (m.cards[0], m.cards[2])

        // 뒤집기 전에는 틀림과 맞음을 고를 수 없다.
        model.mark(flip, known: true)
        #expect(model.face(of: flip) == .front)
        model.reveal(flip)
        #expect(model.face(of: flip) == .back && model.focused(in: model.groups)?.section == "정리와 증명")
        model.mark(flip, known: false)
        #expect(model.face(of: flip) == .answered(known: false, picked: nil))
        #expect(model.current(in: model.groups) == claim.id)

        model.pick(claim, answer: false)
        #expect(model.face(of: claim) == .answered(known: false, picked: false))
        // 답한 카드는 다시 답하지 않는다.
        model.pick(claim, answer: true)
        #expect(model.face(of: claim) == .answered(known: false, picked: false))

        let groups = model.groups
        #expect(model.subtitle(groups) == "2/4" && model.note(groups[1]) == "2/2")
        // 이 절을 다 답하면 키는 다음 절의 카드로 넘어간다.
        #expect(model.current(in: groups) == m.cards[3].id)
        let study = try #require(m.workspace.study(of: graphTheory))
        #expect(study.cards[flip.id]?.status.isOpen == true && study.cards[claim.id]?.status.isOpen == true)
    }

    @Test func aMistakenAnswerIsUndoneAndAnsweredAgain() async throws {
        let m = try made()
        let model = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await model.load()
        let (flip, claim) = (m.cards[0], m.cards[2])
        func record(_ card: StudyCard) throws -> CourseStudy.CardRecord { try #require(m.workspace.study(of: graphTheory)?.cards[card.id]) }

        // 답하지 않은 카드에는 무를 것이 없다.
        #expect(try !model.canUndo(record(flip)))
        model.undo(flip)
        #expect(model.face(of: flip) == .front && m.workspace.error == nil)

        model.reveal(flip)
        model.mark(flip, known: false)
        #expect(try model.canUndo(record(flip)) && record(flip).status.isOpen)
        // 앞뒤 카드는 뒤집어 본 면으로 돌아가고, 무른 답은 세지 않는다.
        model.undo(flip)
        #expect(try model.face(of: flip) == .back && record(flip).status == .untried && !model.canUndo(record(flip)))
        #expect(try record(flip).flips.isEmpty)
        model.mark(flip, known: true)
        #expect(try model.face(of: flip) == .answered(known: true, picked: nil) && record(flip).status == .neverWrong)

        // 참거짓 카드는 문장만 보이는 면으로 돌아가 다시 고른다.
        model.pick(claim, answer: false)
        model.undo(claim)
        #expect(try model.face(of: claim) == .front && record(claim).flips.isEmpty)
        model.pick(claim, answer: true)
        #expect(try model.face(of: claim) == .answered(known: true, picked: true) && model.canUndo(record(claim)))
        #expect(model.note(model.groups[1]) == "2/2")
    }

    // 객관식 카드는 보기를 골라 답하고, 칸을 다시 열면 고른 보기와 함께 답한 면으로 열린다.
    @Test func aChoiceCardKeepsThePickedOptionWhenReopened() async throws {
        let m = try made()
        var card = StudyCard(
            device: m.workspace.device, at: .now, unitId: m.unit, kind: .choice, front: "완전 매칭이 있을 조건", back: "Hall의 정리다.",
            options: ["Tutte", "Hall", "König"], correct: 1)
        card.noteSection = "정리와 증명"
        m.workspace.run(CardSave(course: graphTheory, cards: [card], note: m.note))
        let model = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await model.load()

        model.choose(card, option: 2)
        model.choose(card, option: 1)
        #expect(model.face(of: card) == .answered(known: false, picked: nil, option: 2))
        #expect(model.canUndo(try #require(m.workspace.study(of: graphTheory)?.cards[card.id])))

        let reopened = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await reopened.load()
        #expect(reopened.face(of: card) == .answered(known: false, picked: nil, option: 2))
        reopened.undo(card)
        #expect(reopened.face(of: card) == .front)
        reopened.choose(card, option: 1)
        let again = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await again.load()
        #expect(again.face(of: card) == .answered(known: true, picked: nil, option: 1))
    }

    // 카드를 누르면 옆 칸의 노트가 그 카드의 출처로 간다. 블록에서 만든 카드는 그 블록이고, 아니면 카드를 이은 절이다.
    @Test func aCardOpensItsSourceInTheNote() async throws {
        let m = try made()
        let model = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await model.load()
        // 저장하면서 노트에 이은 카드다.
        let saved = try m.cards.map { card in try #require(m.workspace.study(of: graphTheory)?.cards[card.id]?.card) }
        #expect(model.source(of: saved[1]) == AppLink(.note, m.note, anchor: .heading("용어")))
        // 누른 카드의 절이 "이 절"이 된다.
        #expect(model.focused(in: model.groups)?.section == "용어")
        #expect(model.source(of: saved[0]) == AppLink(.note, m.note, anchor: .heading("정리와 증명")))
        #expect(model.focused(in: model.groups)?.section == "정리와 증명")
        // 없어진 절의 카드는 노트의 처음을 연다.
        #expect(model.source(of: saved[3]) == AppLink(.note, m.note))

        // 블록이 노트에 있으면 블록으로 가고, 지워졌으면 절로 간다.
        var fromBlock = saved[0]
        fromBlock.noteBlockId = "hall"
        #expect(m.workspace.sourceLink(of: fromBlock, in: graphTheory) == AppLink(.note, m.note, anchor: .heading("정리와 증명")))
        let body = "# Hall의 정리\n\n## 용어\n\n이웃 집합\n\n## 정리와 증명\n\n> [!theorem] Hall\n> 조건 ^hall\n"
        m.workspace.run(NoteWrite(course: graphTheory, note: "Notes/기말 02 Hall의 정리.md", text: body))
        #expect(m.workspace.sourceLink(of: fromBlock, in: graphTheory) == AppLink(.note, m.note, anchor: .block("hall")))
        fromBlock.noteId = nil
        #expect(m.workspace.sourceLink(of: fromBlock, in: graphTheory) == nil)
    }

    @Test func renamingASectionMovesItsCardsToTheNote() async throws {
        let m = try made()
        let model = NoteCardsModel(workspace: m.workspace, courseId: graphTheory, noteId: m.note)
        await model.load()
        model.choose(model.groups[0])
        m.workspace.run(NoteWrite(course: graphTheory, note: "Notes/기말 02 Hall의 정리.md", text: "# Hall의 정리\n\n## 정리와 증명\n"))
        await model.load()
        let groups = model.groups
        #expect(groups.map(\.title) == ["정리와 증명", "노트 전체"])
        #expect(groups[1].cards.map(\.card.id) == [m.cards[1].id, m.cards[3].id])
        // 고른 절이 없어지면 넘기지 않은 첫 카드의 절로 돌아간다.
        #expect(model.focused(in: groups)?.section == "정리와 증명")
    }

    @Test func aNoteThatIsGoneHasNoScreen() async throws {
        let workspace = try fixtureWorkspace()
        let model = NoteCardsModel(workspace: workspace, courseId: graphTheory, noteId: UUID())
        await model.load()
        #expect(!model.exists && model.groups.isEmpty && model.current(in: []) == nil)
    }
}
