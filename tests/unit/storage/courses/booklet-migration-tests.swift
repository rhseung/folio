import FolioCore
import FolioDomain
import Foundation
import Testing

@testable import FolioStorage

// v10의 문제에는 종류(증명, 풀이)가 없고 문제집도 없다. v11은 그 문제를 그대로 두고 종류를 글로 어림해 읽는다.
struct BookletMigrationTests {
    let set = UUID(), prove = UUID(), find = UUID(), note = UUID(), device = UUID()

    var v10: JSONValue {
        let at = JSONValue.string("2026-11-01T00:00:00Z")
        let stamp: [String: JSONValue] = ["createdAt": at, "updatedAt": at, "updatedBy": .string(device.uuidString)]
        func problem(_ id: UUID, _ number: String, _ text: String) -> JSONValue {
            .object([
                "id": .string(id.uuidString), "number": .string(number), "text": .string(text), "format": .string("written"),
                "options": .array([]), "unitIds": .array([]), "lecturePages": .array([]), "hint": .string("모르는 필드"),
            ])
        }
        return .object([
            "schemaVersion": .number(10),
            "futureSection": .object(["kept": .bool(true)]),
            "notes": .array([
                .object(
                    stamp.merging([
                        "id": .string(note.uuidString), "path": .string("Notes/기말 02 Hall의 정리.md"), "kind": .string("topic"),
                        "unitIds": .array([]), "tags": .array([]), "math": .string("latex"),
                    ]) { a, _ in a })
            ]),
            "problemSets": .array([
                .object(
                    stamp.merging([
                        "id": .string(set.uuidString), "title": .string("2023 기말"), "source": .string("past_exam"),
                        "futureField": .string("남긴다"),
                        "problems": .array([
                            problem(prove, "1", "Prove that $G$ has a perfect matching."), problem(find, "2", "Find a maximum matching."),
                        ]),
                    ]) { a, _ in a })
            ]),
        ])
    }

    @Test func oldProblemsStayUnsortedAndAreSortedWhenRead() throws {
        var raw = v10
        try CourseFile.keepProblemsUnsorted(&raw)
        #expect(raw == v10)
    }

    @Test func aVersionTenFileOpensAndKeepsUnknownFieldsWhenSaved() throws {
        var raw = v10
        raw["course"] = try JSONFormat.decoder.decode(
            JSONValue.self, from: JSONFormat.encoder.encode(Course(device: device, at: .now, title: "그래프 이론")))
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "course.json")
        try JSONFormat.encoder.encode(raw).write(to: url)

        var doc = try StoredDocument<CourseFile>.read(from: url)
        #expect(doc.fileVersion == 10 && doc.model.booklets.isEmpty)
        #expect(doc.model.problemSets[0].problems.map(\.kind) == [nil, nil] && doc.model.problemSets[0].noteId == nil)
        #expect(doc.model.problemSets[0].problems.map(\.bookletKind) == [.proof, .solve])

        // 종류를 옮기고, 노트의 정리 묶음과 문제집을 만든다.
        let at = Date(timeIntervalSince1970: 1_790_000_000)
        doc.model.problemSets[0].problems[1].kind = .proof
        doc.model.syncTheorems([NoteTheorem(name: "Theorem 1 Hall", statement: "정리", proof: "증명")], of: note, by: device, at: at)
        let theorem = try #require(doc.model.theoremSet(of: note)?.problems.first)
        let booklet = Booklet(device: device, at: at, noteId: note, kind: .proof, problems: [theorem.id, prove])
        doc.model.booklets = [booklet]
        try doc.write(to: url)

        let saved = try JSONFormat.decoder.decode(JSONValue.self, from: Data(contentsOf: url))
        guard case .array(let sets)? = saved["problemSets"], case .array(let problems)? = sets[0]["problems"],
            case .array(let booklets)? = saved["booklets"]
        else {
            Issue.record("no problem sets or booklets")
            return
        }
        #expect(saved["schemaVersion"] == .number(11) && CourseFile.schemaVersion == 11)
        #expect(saved["futureSection"] != nil && sets[0]["futureField"] == .string("남긴다"))
        #expect(problems[0]["hint"] == .string("모르는 필드") && problems[0]["kind"] == nil && problems[1]["kind"] == .string("proof"))
        #expect(sets[1]["source"] == .string("note") && sets[1]["noteId"] == .string(note.uuidString))
        #expect(booklets[0]["kind"] == .string("proof") && booklets[0]["noteId"] == .string(note.uuidString))

        let again = try StoredDocument<CourseFile>.read(from: url)
        #expect(again.model.booklets == [booklet] && again.model.booklet(note: note, kind: .proof)?.problems == [theorem.id, prove])
        #expect(again.model.problemSets.map(\.source) == [.pastExam, .note] && again.model.violations.isEmpty)
    }
}
