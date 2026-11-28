import FolioCore
import FolioDomain
import Foundation
import Testing

// 정리 노트의 정리류 블록은 증명 문제이고 바로 뒤의 증명 블록이 그 풀이다(#577).
struct NoteTheoremTests {
    let theorems = [
        NoteTheorem(name: "Theorem 1 Hall", statement: "Hall의 조건이면 $X$를 포화하는 매칭이 있다.", proof: "$|X|$에 대한 귀납법"),
        NoteTheorem(name: "Corollary 1", statement: "정규 이분 그래프에는 완전 매칭이 있다."),
    ]

    func synced(_ course: PlanCourse, _ list: [NoteTheorem], into file: CourseFile? = nil) -> CourseFile {
        var file = file ?? course.file
        file.syncTheorems(list, of: course.noteId("기말 02 Hall의 정리"), by: course.device, at: course.made)
        return file
    }

    @Test func blocksBecomeProofProblemsOfTheNotesUnits() throws {
        let course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        let file = synced(course, theorems)
        let set = try #require(file.theoremSet(of: hall))
        #expect(set.id == NoteTheorem.setID(note: hall) && set.title == "기말 02 Hall의 정리" && set.source == .note && set.noteId == hall)
        #expect(set.problems.map(\.number) == ["Theorem 1 Hall", "Corollary 1"])
        #expect(set.problems.allSatisfy { $0.kind == .proof && $0.format == .written && $0.unitIds == [course.hall.id] })
        #expect(set.problems[0].solution == "$|X|$에 대한 귀납법" && set.problems[1].solution == nil)
        // 목록이 묶음을 쓰기 전에 보인 문제와 쓴 뒤의 문제가 같은 ID다.
        #expect(set.problems[0].id == NoteTheorem.problemID(note: hall, name: "Theorem 1 Hall"))
        #expect(file.violations.isEmpty)
    }

    @Test func syncingAgainFollowsTheNoteAndKeepsWhatItDoesNotHold() throws {
        let course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        var file = synced(course, theorems)
        // 증명이 없는 정리에 Claude가 써 둔 풀이와 고친 칸 크기는 노트에 없는 값이라 남는다.
        try file.update(\.problemSets, NoteTheorem.setID(note: hall)) { set in
            set.problems[1].solution = "Claude가 쓴 풀이"
            set.problems[1].size = .half
        }
        let same = synced(course, theorems, into: file)
        #expect(same == file)

        var edited = theorems
        edited[0].statement = "고친 글"
        edited.append(NoteTheorem(name: "Lemma 1", statement: "새 보조정리"))
        let again = synced(course, edited, into: file)
        let set = try #require(again.theoremSet(of: hall))
        #expect(set.problems.map(\.number) == ["Theorem 1 Hall", "Corollary 1", "Lemma 1"])
        #expect(set.problems[0].text == "고친 글" && set.problems[0].id == file.problemSets[0].problems[0].id)
        #expect(set.problems[1].solution == "Claude가 쓴 풀이" && set.problems[1].size == .half)
        // 블록이 모두 없어지면 묶음도 없앤다. 빈 묶음은 규칙에 어긋난다.
        #expect(synced(course, [], into: again).theoremSet(of: hall) == nil)
        #expect(synced(course, []).problemSets.isEmpty)
    }

    @Test func removingTheNoteRemovesItsTheoremsAndBooklet() throws {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        var file = synced(course, theorems)
        course.booklets = [
            Booklet(device: course.device, at: course.made, noteId: hall, kind: .proof, problems: file.problemSets[0].problems.map(\.id))
        ]
        file.booklets = course.booklets
        #expect(file.name(of: file.booklets[0]) == "기말 02 Hall의 정리 증명 문제집")
        try file.remove(NoteEntry.self, hall)
        #expect(file.problemSets.isEmpty && file.booklets.isEmpty)
    }

    @Test func oneNoteHoldsOneBookletOfAKind() {
        var course = PlanCourse()
        let hall = course.noteId("기말 02 Hall의 정리")
        var twin = Booklet(device: course.device, at: course.made, noteId: hall, kind: .solve)
        twin.id = UUID()
        course.booklets = [Booklet(device: course.device, at: course.made, noteId: hall, kind: .solve), twin]
        #expect(course.file.violations.map(\.rule.name).contains("Booklet.unique"))
        course.booklets[1].kind = .proof
        #expect(course.file.violations.isEmpty)
    }

    @Test func aProblemWithoutAKindIsSortedByItsWords() {
        let written = { (text: String) in Problem(number: "1", text: text) }
        #expect(written("Prove that $G$ has a perfect matching.").bookletKind == .proof)
        #expect(written("Show that the matching is maximum.").bookletKind == .proof)
        #expect(written("다음을 증명하시오.").bookletKind == .proof)
        #expect(written("Find a maximum matching of $G$.").bookletKind == .solve)
        #expect(written("").bookletKind == .solve)
        // 답이 정해진 형식은 증명하라는 말이 있어도 문제풀이다. 적어 둔 종류는 어림보다 앞선다.
        #expect(Problem(number: "1", text: "Prove or disprove.", format: .trueFalse).bookletKind == .solve)
        #expect(Problem(number: "1", text: "Prove it.", kind: .solve).bookletKind == .solve)
        #expect(Problem(number: "1", text: "Compute it.", kind: .proof).bookletKind == .proof)
        #expect(ProblemKind(stage: .read) == nil && ProblemKind(stage: .proof) == .proof && ProblemKind.solve.stage == .solve)
    }

    @Test func aProblemsKindIsWrittenOnlyWhenSet() throws {
        let plain = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Problem(number: "1"))) as? [String: Any])
        #expect(plain["kind"] == nil)
        let proof = Problem(number: "2", kind: .proof)
        let data = try JSONEncoder().encode(proof)
        #expect((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["kind"] as? String == "proof")
        #expect(try JSONDecoder().decode(Problem.self, from: data) == proof)
    }
}
