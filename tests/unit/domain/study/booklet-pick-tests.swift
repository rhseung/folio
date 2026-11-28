import FolioCore
import FolioDomain
import Foundation
import Testing

// 문제집 만들기의 목록은 그 노트 범위의 문제 가운데 그 종류의 문제다(#577 "정리 노트의 문제집").
struct BookletPickTests {
    struct Fixture {
        var course: PlanCourse
        var matching: UUID
        var hall: UUID
        var homework: ProblemSet
        var past: ProblemSet
        var textbook: ProblemSet
    }

    // 매칭 노트는 매칭 단원에 이어져 그 하위 단원(Hall의 정리, 증가 경로)까지가 범위다. Hall의 정리 노트는 Hall의 정리 단원만이다.
    func fixture() -> Fixture {
        var course = PlanCourse()
        let matching = course.note("기말 01 매칭", [course.matching.id])
        let hall = course.noteId("기말 02 Hall의 정리")
        func set(_ title: String, _ source: ProblemSource, _ problems: [Problem]) -> ProblemSet {
            ProblemSet(device: course.device, at: course.made, title: title, source: source, problems: problems)
        }
        let textbook = set(
            "교재 7.4", .textbook,
            [Problem(number: "1", text: "Find a maximum matching.", unitIds: [course.hall.id])])
        let homework = set(
            "HW06", .assignment,
            [
                Problem(number: "1", text: "Find a maximum matching.", unitIds: [course.hall.id]),
                Problem(number: "2", text: "Prove that the graph has a perfect matching.", unitIds: [course.hall.id]),
                Problem(number: "3", text: "Find an augmenting path.", unitIds: [course.paths.id]),
                Problem(number: "4", text: "Color the graph.", unitIds: [course.coloring.id]),
            ])
        let past = set(
            "2023 기말", .pastExam,
            [
                Problem(number: "5", text: "Show that Hall's condition holds.", unitIds: [course.hall.id]),
                // 사용자가 옮긴 종류는 글의 어림보다 앞선다.
                Problem(number: "6", text: "Show that the matching is stable.", unitIds: [course.hall.id], kind: .solve),
                Problem(number: "7", text: "모든 정규 이분 그래프에는 완전 매칭이 있다.", format: .trueFalse, unitIds: [course.hall.id]),
            ])
        // 교재가 과목에 먼저 들어왔어도 목록에서는 재료의 차례를 따른다.
        course.sets = [textbook, homework, past]
        return Fixture(course: course, matching: matching, hall: hall, homework: homework, past: past, textbook: textbook)
    }

    func titles(_ rows: [BookletPick.Row]) -> [String] { rows.map { "\($0.set) \($0.record.problem.number)" } }

    @Test func theListIsTheNotesScopeSplitByKind() {
        let f = fixture()
        let study = f.course.study(now: PlanCourse.at(12, 8))
        let solve = BookletPick(note: f.hall, kind: .solve)
        #expect(titles(solve.rows(in: study)) == ["HW06 1", "2023 기말 6", "2023 기말 7"])
        let proof = BookletPick(note: f.hall, kind: .proof)
        #expect(titles(proof.rows(in: study)) == ["HW06 2", "2023 기말 5"])
        // 단원에 이은 노트는 그 하위 단원의 문제까지 본다. 범위 밖 단원(채색)의 문제는 뜨지 않는다.
        #expect(titles(BookletPick(note: f.matching, kind: .solve).rows(in: study)) == ["HW06 1", "HW06 3", "2023 기말 6", "2023 기말 7"])
        #expect(BookletPick(note: UUID(), kind: .solve).rows(in: study).isEmpty)
    }

    @Test func assignmentsPastExamsAndLecturesStartOnAndTheTextbookAddsWhenTurnedOn() {
        let f = fixture()
        let study = f.course.study(now: PlanCourse.at(12, 8))
        var pick = BookletPick(note: f.hall, kind: .solve)
        // 문제가 없는 렉처도 재료로 보이고, 교재는 꺼진 채로 보인다. 문제가 없는 연습은 보이지 않는다.
        #expect(pick.sourceRows(in: study).map(\.source) == [.assignment, .pastExam, .lecture, .textbook])
        #expect(pick.sourceRows(in: study).map(\.isOn) == [true, true, true, false])
        #expect(pick.sourceRows(in: study).map(\.count) == [1, 2, 0, 1])
        #expect(pick.sourceRows(in: study).map(\.sets) == [["HW06"], ["2023 기말"], [], ["교재 7.4"]])
        #expect(pick.picked(in: study).count == 3)

        pick.toggle(.textbook)
        #expect(titles(pick.rows(in: study)) == ["HW06 1", "2023 기말 6", "2023 기말 7", "교재 7.4 1"])
        pick.toggle(.pastExam)
        #expect(titles(pick.rows(in: study)) == ["HW06 1", "교재 7.4 1"])
        #expect(pick.picked(in: study) == [f.homework.problems[0].id, f.textbook.problems[0].id])
    }

    @Test func droppedProblemsStayInTheListUnpicked() {
        let f = fixture()
        let study = f.course.study(now: PlanCourse.at(12, 8))
        var pick = BookletPick(note: f.hall, kind: .solve)
        pick.toggle(f.past.problems[1].id)
        #expect(pick.rows(in: study).map(\.picked) == [true, false, true])
        #expect(pick.picked(in: study) == [f.homework.problems[0].id, f.past.problems[2].id])
        pick.toggle(f.past.problems[1].id)
        #expect(pick.picked(in: study).count == 3)
    }

    @Test func theNotesTheoremsLeadTheProofListAndOtherNotesTheoremsStayOut() {
        var f = fixture()
        var file = f.course.file
        file.syncTheorems(
            [NoteTheorem(name: "Theorem 1 Hall", statement: "Hall의 조건이면 포화하는 매칭이 있다.", proof: "귀납법")], of: f.hall, by: f.course.device,
            at: f.course.made)
        // 같은 단원에 이은 다른 노트의 정리는 그 노트의 문제집에만 들어간다.
        let other = f.course.note("기말 03 Hall의 정리 응용", [f.course.hall.id])
        file.notes = f.course.notes
        file.syncTheorems([NoteTheorem(name: "Lemma 1", statement: "다른 노트의 보조정리")], of: other, by: f.course.device, at: f.course.made)
        f.course.sets = file.problemSets
        let study = f.course.study(now: PlanCourse.at(12, 8))

        let proof = BookletPick(note: f.hall, kind: .proof)
        #expect(titles(proof.rows(in: study)) == ["기말 02 Hall의 정리 Theorem 1 Hall", "HW06 2", "2023 기말 5"])
        #expect(proof.sourceRows(in: study).first { $0.source == .lecture }?.count == 1)
        #expect(BookletPick(note: f.hall, kind: .solve).rows(in: study).allSatisfy { $0.source != .lecture })
        #expect(titles(BookletPick(note: other, kind: .proof).rows(in: study)).first == "기말 03 Hall의 정리 응용 Lemma 1")
    }

    @Test func rebuildingStartsFromWhatTheBookletHolds() {
        let f = fixture()
        let study = f.course.study(now: PlanCourse.at(12, 8))
        let booklet = Booklet(
            device: f.course.device, at: f.course.made, noteId: f.hall, kind: .solve,
            problems: [f.homework.problems[0].id, f.textbook.problems[0].id], sources: [.assignment, .pastExam, .textbook])
        let pick = BookletPick(booklet, in: study)
        #expect(pick.sources == [.assignment, .pastExam, .textbook])
        #expect(pick.picked(in: study) == booklet.problems)
        // 문제집을 만든 뒤에 뽑은 문제는 빠진 채로 뜬다.
        #expect(titles(pick.rows(in: study).filter { !$0.picked }) == ["2023 기말 6", "2023 기말 7"])
    }

    @Test func aBookletsIdentityComesFromItsNoteAndKind() {
        let note = UUID()
        #expect(Booklet.id(note: note, kind: .proof) == Booklet.id(note: note, kind: .proof))
        #expect(Booklet.id(note: note, kind: .proof) != Booklet.id(note: note, kind: .solve))
        #expect(Booklet.id(note: note, kind: .proof) != Booklet.id(note: UUID(), kind: .proof))
        #expect(Booklet(device: UUID(), at: .now, noteId: note, kind: .solve).id == Booklet.id(note: note, kind: .solve))
    }
}
