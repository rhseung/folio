import FolioActions
import FolioDomain
import Foundation
import Testing

@testable import Folio

@MainActor
struct CardFlipModelTests {
    @Test func theDeckStaysFixedWhileFlippingAndAgainKeepsOnlyUnknownCards() throws {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        let cards = ["가", "나", "다"].map { StudyCard(device: workspace.device, at: .now, unitId: unit, front: $0, back: "뜻") }
        _ = try workspace.runThrowing(CardSave(course: graphTheory, cards: cards, movedFrom: nil))

        let model = CardFlipModel(workspace: workspace, courseId: graphTheory, unitId: unit)
        #expect(model.title == "매칭")
        // 노트에 잇지 않은 카드에는 열 출처가 없다.
        #expect(!model.hasSource && model.source == nil)
        let order = model.deck.map(\.id)
        try #require(order.count == 3)
        model.flip()
        model.mark(known: false)
        #expect(!model.flipped && model.deck.map(\.id) == order)
        model.mark(known: true)
        model.mark(known: true)
        #expect(model.isDone)

        model.againUnknown()
        #expect(model.deck.map(\.id) == [order[0]] && model.index == 0 && !model.isDone)
        #expect(workspace.study(of: graphTheory)?.flipDeck(unit: unit).first?.card.id == order[0])
    }

    // 참거짓 카드는 뒤집지 않고 답을 고른다. 고르면 이유를 보이며 기다리고, 맞히면 맞음, 틀리면 틀림으로 센다.
    @Test func aTrueFalseCardIsAnsweredByPicking() throws {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        let cards = [true, false].map { answer in
            StudyCard(
                device: workspace.device, at: .now, unitId: unit, kind: .trueFalse, front: answer ? "참인 문장" : "거짓인 문장", back: "이유",
                answer: answer)
        }
        _ = try workspace.runThrowing(CardSave(course: graphTheory, cards: cards, movedFrom: nil))

        let model = CardFlipModel(workspace: workspace, courseId: graphTheory, unitId: unit)
        #expect(model.current?.id == cards[0].id && model.picked == nil)
        // 앞뒤 카드의 길로는 넘어가지 않는다.
        model.mark(known: true)
        #expect(model.index == 0 && model.known.isEmpty)
        model.pick(true)
        #expect(model.picked == true && model.index == 0)
        // 답을 본 뒤에 다시 고를 수 없다.
        model.pick(false)
        #expect(model.known == [cards[0].id] && model.unknown.isEmpty)
        model.next()
        model.pick(true)
        #expect(model.unknown == [cards[1].id] && model.resultLine == "맞음 1, 틀림 1")
        model.next()
        #expect(model.isDone && model.picked == nil)

        let study = try #require(workspace.study(of: graphTheory))
        #expect(study.cards[cards[0].id]?.status == .neverWrong && study.cards[cards[1].id]?.status.isOpen == true)
    }

    // 객관식 카드는 보기를 고른다. 고른 뒤에는 다른 보기를 고를 수 없고, 되돌리면 같은 카드에서 다시 고른다.
    @Test func aChoiceCardIsAnsweredByChoosingAnOption() throws {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        let card = StudyCard(
            device: workspace.device, at: .now, unitId: unit, kind: .choice, front: "완전 매칭이 있을 조건", back: "Hall의 정리다.",
            options: ["Tutte", "Hall", "König"], correct: 1)
        _ = try workspace.runThrowing(CardSave(course: graphTheory, cards: [card], movedFrom: nil))

        let model = CardFlipModel(workspace: workspace, courseId: graphTheory, unitId: unit)
        model.choose(0)
        model.choose(1)
        #expect(model.option == 0 && model.hasPicked && model.unknown == [card.id] && model.canUndo)
        model.undo()
        #expect(model.option == nil && model.index == 0 && !model.flipped && model.answered.isEmpty)
        model.choose(1)
        #expect(model.known == [card.id] && workspace.study(of: graphTheory)?.cards[card.id]?.flips.map(\.pick) == [1])
        model.next()
        #expect(model.isDone && model.option == nil)
    }

    // 무르기는 방금 답한 카드로 돌아간다. 앞뒤 카드는 답하자마자 넘어가므로 앞 카드의 뒤집어 본 면이다.
    @Test func undoStepsBackToTheCardJustAnswered() throws {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        let cards =
            ["가", "나"].map { StudyCard(device: workspace.device, at: .now, unitId: unit, front: $0, back: "뜻") } + [
                StudyCard(device: workspace.device, at: .now, unitId: unit, kind: .trueFalse, front: "참인 문장", back: "이유", answer: true)
            ]
        _ = try workspace.runThrowing(CardSave(course: graphTheory, cards: cards, movedFrom: nil))
        func status(_ i: Int) -> WrongStatus? { workspace.study(of: graphTheory)?.cards[cards[i].id]?.status }

        let model = CardFlipModel(workspace: workspace, courseId: graphTheory, unitId: unit)
        try #require(model.deck.map(\.id) == cards.map(\.id))
        #expect(!model.canUndo)
        model.flip()
        model.mark(known: false)
        #expect(model.index == 1 && model.canUndo && status(0)?.isOpen == true)
        model.undo()
        #expect(model.index == 0 && model.flipped && model.unknown.isEmpty && !model.canUndo && status(0) == .untried)

        model.mark(known: true)
        model.flip()
        model.mark(known: true)
        model.pick(false)
        #expect(model.canUndo && model.unknown == [cards[2].id] && status(2)?.isOpen == true)
        // 참거짓 카드는 문장만 보이는 면으로 돌아가 다시 고른다.
        model.undo()
        #expect(model.index == 2 && model.picked == nil && model.unknown.isEmpty && status(2) == .untried)
        model.pick(true)
        model.next()
        #expect(model.isDone && model.known == cards.map(\.id) && status(2) == .neverWrong)

        // 다 넘긴 뒤에도 마지막 답을 무르면 그 카드로 돌아간다.
        model.undo()
        #expect(!model.isDone && model.current?.id == cards[2].id && model.picked == nil && model.known.count == 2)
    }

    // 노트를 지워도 카드에는 그 노트의 ID가 남는다. 지운 노트를 여는 "노트에서 보기"는 뜨지 않는다.
    @Test func aCardOfARemovedNoteOffersNoSource() throws {
        let workspace = try fixtureWorkspace()
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        let note = try #require(
            workspace.run(NoteAdd(course: graphTheory, title: "기말 02 Hall의 정리", kind: .unit, body: "# Hall의 정리\n", units: [unit]))?.made)
        let card = StudyCard(device: workspace.device, at: .now, unitId: unit, front: "Hall의 조건", back: "뜻")
        _ = try workspace.runThrowing(CardSave(course: graphTheory, cards: [card], note: note))

        let tied = CardFlipModel(workspace: workspace, courseId: graphTheory, unitId: unit)
        #expect(tied.current?.noteId == note && tied.hasSource && tied.source == AppLink(.note, note))

        // 노트를 지운 뒤의 과목 문서다. 휴지통으로 옮기는 일까지 하지 않고 노트 목록에서만 뺀다.
        try ActionContext(gist: try #require(workspace.gist), device: workspace.device).edit(graphTheory) { file in
            file.notes.removeAll { $0.id == note }
        }
        workspace.reload()
        let orphaned = CardFlipModel(workspace: workspace, courseId: graphTheory, unitId: unit)
        #expect(orphaned.current?.noteId == note && !orphaned.hasSource && orphaned.source == nil)
    }
}
