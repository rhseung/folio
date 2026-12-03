import FolioCore
import FolioDomain
import Foundation
import Testing

struct NoteDeckTests {
    @Test func cardsStackInSectionOrderAndLostSectionsFallToTheNote() {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        let proof = course.card("Hall의 조건", note: hall, section: "정리와 증명")
        let term = course.card("이웃 집합", note: hall, section: "용어")
        let renamed = course.card("옛 절의 카드", note: hall, section: "보기")
        let loose = course.card("노트의 카드", note: hall)
        let claim = course.card("정규 이분 그래프에는 완전 매칭이 있다.", note: hall, section: "정리와 증명", answer: true)
        course.card("다른 노트", note: course.noteId("기말 10 증가 경로"), section: "용어")

        let deck = course.study(now: PlanCourse.at(12, 8)).noteDeck(hall, sections: ["Hall의 정리", "용어", "정리와 증명", "용어"])
        // 카드가 없는 절은 묶음이 되지 않는다. 같은 이름의 절이 둘이면 앞의 것이다.
        #expect(deck.groups.map(\.section) == ["용어", "정리와 증명", nil])
        #expect(deck.groups.map { $0.cards.map(\.card.id) } == [[term.id], [proof.id, claim.id], [renamed.id, loose.id]])
        #expect(deck.progress == PlanProgress(done: 0, total: 5))
    }

    @Test func aDeckCountsWhatThePlanCounts() throws {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        let cards = [
            course.card("a", note: hall, section: "용어"), course.card("b", note: hall, section: "용어"), course.card("c", note: hall),
        ]
        func flips(_ list: [(Int, Date)]) -> StudyLog {
            StudyLog(flips: list.map { (at: $0.1, event: CardFlipEvent(cardId: cards[$0.0].id, known: true)) })
        }
        let log = flips([(0, PlanCourse.at(12, 7, 20)), (1, PlanCourse.at(12, 8, 10)), (2, PlanCourse.at(12, 8, 11))])

        // 계획에 없는 노트는 넘긴 적이 있는 카드를 모두 센다.
        let free = course.study(now: PlanCourse.at(12, 8, 12), log: log)
        #expect(free.readExam(ofNote: hall) == nil && free.noteDeck(hall, sections: ["용어"]).progress.done == 3)

        let placed = try #require(
            course.study(now: PlanCourse.at(12, 8)).place(course.exam, proofs: [], settings: Settings(), calendar: PlanCourse.calendar))
        course.exam.plan = placed.plan
        course.exam.planPeriod = placed.period
        let study = course.study(now: PlanCourse.at(12, 8, 12), log: log)
        let read = try #require(course.exam.plan.first { $0.target == .note(hall, .read) })
        let deck = study.noteDeck(hall, sections: ["용어"])
        #expect(study.readExam(ofNote: hall)?.readStart == PlanCourse.day(12, 8))
        #expect(deck.groups.map(\.progress) == [PlanProgress(done: 1, total: 2), PlanProgress(done: 1, total: 1)])
        #expect(deck.progress == study.progress(of: read))
    }

    // 칸을 다시 열면 넘긴 수에 센 카드만 답한 면으로 열고, 그 카드의 마지막 답을 보인다.
    @Test func aReopenedDeckShowsTheLastAnswerOfEachCountedCard() throws {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        let cards = [course.card("a", note: hall), course.card("b", note: hall), course.card("c", note: hall)]
        let placed = try #require(
            course.study(now: PlanCourse.at(12, 8)).place(course.exam, proofs: [], settings: Settings(), calendar: PlanCourse.calendar))
        course.exam.plan = placed.plan
        course.exam.planPeriod = placed.period
        let log = StudyLog(flips: [
            (at: PlanCourse.at(12, 7, 20), event: CardFlipEvent(cardId: cards[0].id, known: true)),
            (at: PlanCourse.at(12, 8, 10), event: CardFlipEvent(cardId: cards[1].id, known: false)),
            (at: PlanCourse.at(12, 9, 10), event: CardFlipEvent(cardId: cards[1].id, known: true)),
            (at: PlanCourse.at(12, 9, 11), event: CardFlipEvent(cardId: cards[2].id, known: false, pick: 3)),
        ])
        let study = course.study(now: PlanCourse.at(12, 9, 12), log: log)
        #expect(study.readExam(ofNote: hall)?.readStart == PlanCourse.day(12, 8))
        let group = try #require(study.noteDeck(hall, sections: []).groups.first)
        // 기간 전에 넘긴 a는 이 시험의 정독으로 세지 않으므로 풀지 않은 카드로 연다.
        #expect(group.answers == [cards[1].id: true, cards[2].id: false])
        #expect(group.read == group.answers.count)
        // 객관식 카드에서 고른 보기는 맞음과 틀림만으로 되짚을 수 없어 마지막 답의 것을 함께 든다.
        #expect(group.picks == [cards[2].id: 3])
    }

    @Test func aTrueFalseCardIsKnownWhenThePickMatchesItsAnswer() {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        let claim = course.card("모든 이분 그래프에는 완전 매칭이 있다.", note: hall, answer: false)
        let flip = course.card("Hall의 조건", note: hall)
        #expect(claim.kind == .trueFalse && claim.knows(picking: false) && !claim.knows(picking: true))
        #expect(flip.kind == .flip && flip.answer == nil && !flip.knows(picking: true))
    }

    @Test func cardsWrittenBeforeKindsAreFlipCards() throws {
        let unit = UUID()
        let old = #"{"unitId":"\#(unit.uuidString)","front":"매칭","back":"공통 끝점이 없는 변의 집합"}"#
        let card = try JSONDecoder().decode(StudyCard.self, from: Data(old.utf8))
        #expect(card.kind == .flip && card.answer == nil && card.noteSection == nil)

        var asked = StudyCard(device: UUID(), at: .distantPast, unitId: unit, kind: .trueFalse, front: "문장", back: "이유", answer: false)
        asked.noteId = UUID()
        asked.noteSection = "정리와 증명"
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(asked)) as? [String: Any])
        #expect(json["kind"] as? String == "true_false" && json["answer"] as? Bool == false)
        #expect(json["noteSection"] as? String == "정리와 증명")
        #expect(try JSONDecoder().decode(StudyCard.self, from: JSONEncoder().encode(asked)) == asked)
        // 앞뒤 카드는 답을 가지지 않는다.
        #expect(StudyCard(device: UUID(), at: .distantPast, unitId: unit, front: "a", back: "b", answer: true).answer == nil)
    }

    // 카드를 누르면 가는 자리다. 카드를 만든 블록이 먼저이고, 그 블록이 노트에서 없어졌으면 카드를 이은 절이다.
    @Test func aCardOpensItsBlockThenItsSectionThenTheNote() {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        var card = course.card("Hall의 조건", note: hall, section: "정리와 증명")
        card.noteBlockId = "hall"
        let sections = ["용어", "정리와 증명"]
        #expect(card.sourceLink(blocks: ["hall"], sections: sections) == AppLink(.note, hall, anchor: .block("hall")))
        #expect(card.sourceLink(blocks: [], sections: sections) == AppLink(.note, hall, anchor: .heading("정리와 증명")))
        // 절의 제목도 바뀌었으면 가리킬 자리가 없으므로 노트의 처음을 연다.
        #expect(card.sourceLink(blocks: [], sections: ["용어"]) == AppLink(.note, hall))
        // 노트를 지워도 카드의 `noteId`는 남는다. 열 출처가 있는지는 그 노트가 지금 과목에 있는지로 본다.
        #expect(course.file.hasSource(card))
        var orphan = card
        orphan.noteId = UUID()
        #expect(!course.file.hasSource(orphan))
        card.noteId = nil
        #expect(card.sourceLink(blocks: ["hall"], sections: sections) == nil && !course.file.hasSource(card))
    }
}
