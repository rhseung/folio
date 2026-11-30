import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

struct CardFlipsTests {
    static let d1 = PlanCourse.day(12, 8)
    static let d2 = PlanCourse.day(12, 9)

    static func flip(_ day: LocalDate, _ known: Bool = true) -> CardFlips.Flip { CardFlips.Flip(id: UUID(), day: day, known: known) }
    static func undo(_ flip: CardFlips.Flip, on day: LocalDate) -> CardFlips.Undo { CardFlips.Undo(flipId: flip.id ?? UUID(), day: day) }

    @Test func anUndoTakesBackTheFlipItNamesOnItsStudyDay() {
        let (d1, d2) = (Self.d1, Self.d2)
        let (known, missed) = (Self.flip(d1, true), Self.flip(d1, false))
        let none = CardFlips(flips: [], undos: [])
        #expect(none.kept.isEmpty && none.undoable(on: d1) == nil)
        // 무를 수 있는 것은 가장 최근 줄이고, 그 줄을 넘긴 공부일 안에서다.
        let answered = CardFlips(flips: [known, missed], undos: [])
        #expect(answered.undoable(on: d1) == missed.id && answered.undoable(on: d2) == nil)

        // 무른 줄은 세지 않고, 다시 넘길 때까지 더 무를 줄이 없다. 같은 줄을 두 번 물러도 한 번 무른 것이다.
        let undone = CardFlips(flips: [known, missed], undos: [Self.undo(missed, on: d1)])
        #expect(undone.kept == [known] && undone.undoable(on: d1) == nil)
        #expect(CardFlips(flips: [known, missed], undos: [Self.undo(missed, on: d1), Self.undo(missed, on: d1)]) == undone)

        // 다음 공부일에 쓴 무른 줄과 없는 줄을 가리키는 무른 줄은 아무것도 무르지 않는다.
        #expect(CardFlips(flips: [missed], undos: [Self.undo(missed, on: d2)]).kept == [missed])
        #expect(CardFlips(flips: [missed], undos: [Self.undo(Self.flip(d1), on: d1)]).kept == [missed])
        // 로그에서 읽지 않아 ID가 없는 줄은 무를 수 없다.
        #expect(CardFlips(flips: [CardFlips.Flip(day: d1, known: false)], undos: []).undoable(on: d1) == nil)

        // 무른 뒤 다시 답하면 새 답만 남고, 그 답은 다시 무를 수 있다.
        let again = Self.flip(d1, true)
        let retried = CardFlips(flips: [missed, again], undos: [Self.undo(missed, on: d1)])
        #expect(retried.kept == [again] && retried.undoable(on: d1) == again.id)
    }

    // 넘긴 줄은 시각 순이므로 공부일은 `turn`번째 줄부터 다음 날이다. `picks`의 줄을 그 줄의 공부일에 무른다.
    static func lines(_ knowns: [Bool], turn: Int, picks: [Int]) -> (flips: [CardFlips.Flip], undos: [CardFlips.Undo]) {
        let flips = knowns.enumerated().map { i, known in flip(i < turn ? d1 : d2, known) }
        guard !flips.isEmpty else { return ([], []) }
        return (flips, picks.map { flips[$0 % flips.count] }.map { undo($0, on: $0.day) })
    }

    @Test func keptFlipsAreTheFlipsInOrderWithoutTheUndoneOnes() async {
        await propertyCheck(input: Gen.bool.array(of: 0...10), Gen.int(in: 0...10), Gen.int(in: 0...9).array(of: 0...6)) {
            knowns, turn, picks in
            let (flips, undos) = Self.lines(knowns, turn: turn, picks: picks)
            let undone = Set(undos.map(\.flipId))
            let lines = CardFlips(flips: flips, undos: undos)
            #expect(lines.kept == flips.filter { !undone.contains($0.id ?? UUID()) })
            if undos.isEmpty { #expect(lines.kept == flips) }
            // 가장 최근 줄을 무르지 않았을 때만, 그 줄을 넘긴 날에 무를 수 있다.
            let last = flips.last
            #expect(
                lines.undoable(on: Self.d2)
                    == (last.map { $0.day == Self.d2 && !undone.contains($0.id ?? UUID()) } == true ? last?.id : nil))
        }
    }

    @Test func undoingOnAnotherStudyDayChangesNothing() async {
        await propertyCheck(input: Gen.bool.array(of: 1...10), Gen.int(in: 0...10), Gen.int(in: 0...9).array(of: 1...6)) {
            knowns, turn, picks in
            let (flips, undos) = Self.lines(knowns, turn: turn, picks: picks)
            let late = undos.map { CardFlips.Undo(flipId: $0.flipId, day: $0.day == Self.d1 ? Self.d2 : Self.d1) }
            #expect(CardFlips(flips: flips, undos: late) == CardFlips(flips: flips, undos: []))
        }
    }
}

// 과목의 집계는 무른 답을 빼고 센다. 하루 경계는 새벽 4시다.
struct CardUndoStudyTests {
    typealias Flipped = (at: Date, event: CardFlipEvent)

    func flip(_ card: StudyCard, _ at: Date, known: Bool = true) -> Flipped {
        (at, CardFlipEvent(id: UUID(), cardId: card.id, known: known))
    }
    func unflip(_ flip: Flipped, _ at: Date) -> (at: Date, event: CardUnflipEvent) {
        (at, CardUnflipEvent(cardId: flip.event.cardId, flipId: flip.event.id ?? UUID()))
    }

    @Test func anAnswerCanBeUndoneUntilTheStudyDayEnds() {
        var course = PlanCourse()
        let card = course.card("Hall의 조건", note: course.noteId("기말 02 Hall의 정리"))
        let missed = flip(card, PlanCourse.at(12, 9, 3, 58), known: false)
        let log = StudyLog(flips: [missed])
        // 새벽 3시 59분은 아직 12월 8일의 공부일이고, 4시부터는 다음 공부일이다.
        #expect(course.study(now: PlanCourse.at(12, 9, 3, 59), log: log).cards[card.id]?.undoableFlip == missed.event.id)
        #expect(course.study(now: PlanCourse.at(12, 9, 4, 0), log: log).cards[card.id]?.undoable == false)

        // 경계를 넘겨 쓴 무른 줄은 어제의 답을 무르지 않는다.
        var late = log
        late.unflips = [unflip(missed, PlanCourse.at(12, 9, 4, 1))]
        let kept = course.study(now: PlanCourse.at(12, 9, 4, 2), log: late).cards[card.id]
        #expect(kept?.flips.count == 1 && kept?.status == .open(since: PlanCourse.day(12, 8)))

        var sameDay = log
        sameDay.unflips = [unflip(missed, PlanCourse.at(12, 9, 3, 59))]
        let undone = course.study(now: PlanCourse.at(12, 9, 3, 59), log: sameDay).cards[card.id]
        #expect(undone?.flips.isEmpty == true && undone?.status == .untried && undone?.undoable == false)
    }

    @Test func statusAndReadingCountTheAnswerGivenAfterAnUndo() throws {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        let cards = [course.card("a", note: hall), course.card("b", note: hall)]
        let placed = try #require(
            course.study(now: PlanCourse.at(12, 8)).place(course.exam, proofs: [], settings: Settings(), calendar: PlanCourse.calendar))
        course.exam.plan = placed.plan
        course.exam.planPeriod = placed.period
        let read = try #require(course.exam.plan.first { $0.target == .note(hall, .read) })

        // 잘못 누른 모름을 무르면 넘긴 카드가 아니고 모르는 카드도 아니다.
        let missed = flip(cards[1], PlanCourse.at(12, 9, 10, 1), known: false)
        var log = StudyLog(
            flips: [flip(cards[0], PlanCourse.at(12, 9, 10)), missed], unflips: [unflip(missed, PlanCourse.at(12, 9, 10, 2))])
        let undone = course.study(now: PlanCourse.at(12, 9, 10, 3), log: log)
        #expect(undone.progress(of: read) == PlanProgress(done: 1, total: 2))
        #expect(undone.noteDeck(hall, sections: []).progress.done == 1)
        #expect(undone.cards[cards[1].id]?.status == .untried && undone.flipDeck(unit: nil).first?.card.id == cards[1].id)
        let unit = try #require(course.file.units.first { $0.id == cards[1].unitId })
        let progress = undone.progress(of: unit, notes: 0)
        #expect(progress.cardsFlipped == 1 && progress.cardsUnknown == 0)

        // 다시 앎으로 답하면 틀린 적이 없는 카드다. 무르지 않았다면 같은 날의 앎은 "다시 확인"으로 남는다.
        log.flips.append(flip(cards[1], PlanCourse.at(12, 9, 10, 4)))
        let again = course.study(now: PlanCourse.at(12, 9, 10, 5), log: log)
        #expect(again.cards[cards[1].id]?.status == .neverWrong && again.isDone(read))
        log.unflips = []
        #expect(course.study(now: PlanCourse.at(12, 9, 10, 5), log: log).cards[cards[1].id]?.status.isRecheck == true)
    }
}
