import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Testing

@testable import FolioCLI

struct MaterialNoteStudyTests {
    let h = Harness()
    let course = Harness.graphTheory
    static let track = ["material", "track", "EC4207"]
    static let unit = UUID(uuidString: "A0000000-0000-4000-8000-0000000000B1")!
    static let addUnit = ["run", "unit", "add", "--input", #"{"course":"EC4207","title":"매칭","id":"\#(unit.uuidString)"}"#]
    static let card = UUID(uuidString: "A0000000-0000-4000-8000-0000000000C1")!
    static let set = UUID(uuidString: "A0000000-0000-4000-8000-0000000000D1")!
    static let addSet = ["problem-set", "add", "EC4207", "Exercise 1", "1", "3a", "--id", set.uuidString]
    static let noteID = UUID(uuidString: "6f1d2c4e-8a3b-4f5e-9c1d-2b7a8e0f3d41")!
    static let exam = UUID(uuidString: "A0000000-0000-4000-8000-0000000000E7")!
    static let addExam = ["exam", "add", "EC4207", "Midterm", "--id", exam.uuidString]

    func material(_ gist: GISTStore, _ name: String) throws -> UUID {
        try #require(try h.file(gist).materials.first { $0.path.hasSuffix(name) }).id
    }

    func scratch(_ name: String, _ text: String) throws -> String {
        let url = FileManager.default.temporaryDirectory.appending(path: "folio-cli-\(UUID().uuidString)").appending(path: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    func cardsFile() throws -> String {
        let card = StudyCard(id: Self.card, device: h.device, at: h.now, unitId: Self.unit, front: "최대 매칭의 정의", back: "더 큰 매칭이 없는 매칭")
        return try scratch("cards.json", String(decoding: try JSONEncoder.folio.encode([card]), as: UTF8.self))
    }

    static let claim = UUID(uuid: (0xA0, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 0xC2))

    // 참거짓 카드와 절에 이은 앞뒤 카드다. 노트는 `--note`로 잇는다.
    func noteCards() throws -> [StudyCard] {
        var term = StudyCard(id: Self.card, device: h.device, at: h.now, unitId: Self.unit, front: "최대 매칭의 정의", back: "더 큰 매칭이 없는 매칭")
        term.noteSection = "Definition"
        let claim = StudyCard(
            id: Self.claim, device: h.device, at: h.now, unitId: Self.unit, kind: .trueFalse, front: "극대 매칭은 최대 매칭이다",
            back: "경로 $P_4$의 가운데 간선은 극대이지만 최대가 아니다.", answer: false)
        return [term, claim]
    }

    func noteCardsFile() throws -> String {
        try scratch("note-cards.json", String(bytes: try JSONEncoder.folio.encode(try noteCards()), encoding: .utf8) ?? "")
    }

    // MARK: Materials

    @Test func trackRegistersFilesAndAssignmentFolders() throws {
        try h.expectSame(["material", "track"]) { _ in MaterialTrack(course: nil) }
        let gist = try Harness.fixtureCopy()
        _ = h.cli(["material", "track"], gist: gist)
        let f = try h.file(GISTStore(url: gist))
        #expect(f.assignments.map(\.title).sorted() == ["HW03", "SP01"])
        #expect(f.assignments.allSatisfy { $0.status == .todo })
        #expect(f.materials.contains { $0.path == "Lectures/05_Matchings.pdf" })

        let past = try h.file(GISTStore(url: gist), UUID(uuidString: "C0000000-0000-4000-8000-000000000001")!)
        #expect(past.assignments.map(\.title) == ["HW01"])
        #expect(past.assignments.first?.status == .submitted)
    }

    @Test func trackFilesOnlyLeavesAssignmentFoldersAlone() throws {
        try h.expectSame(["material", "track", "EC4207", "--files-only"]) { _ in MaterialTrack(course: course, assignments: false) }
        let gist = try Harness.fixtureCopy()
        let before = try h.file(GISTStore(url: gist)).assignments
        _ = h.cli(["material", "track", "EC4207", "--files-only"], gist: gist)
        let f = try h.file(GISTStore(url: gist))
        #expect(f.assignments == before)
        #expect(f.materials.contains { $0.path == "Assignments/HW03/26h3.pdf" })
        #expect(f.materials.contains { $0.path == "Lectures/05_Matchings.pdf" })
    }

    @Test func linkSession() throws {
        try h.expectSame(
            ["material", "link", "EC4207/05_Matchings.pdf", "10-28", "--pages", "3-12"], setup: [Self.track, SessionCommandTests.add]
        ) { gist in
            MaterialLinkSession(
                course: course, material: try material(gist, "05_Matchings.pdf"), session: SessionCommandTests.id, firstPage: 3,
                lastPage: 12)
        }
    }

    @Test func sessionProgress() throws {
        try h.expectSame(
            ["session", "progress", "EC4207/10-28", "05_Matchings.pdf:3-12", "Problems.pdf:7"],
            setup: [Self.track, SessionCommandTests.add]
        ) { gist in
            SessionProgress(
                course: course, session: SessionCommandTests.id,
                ranges: [
                    SessionMaterial(materialId: try material(gist, "05_Matchings.pdf"), firstPage: 3, lastPage: 12),
                    SessionMaterial(materialId: try material(gist, "Study/Problems.pdf"), firstPage: 7, lastPage: 7),
                ])
        }
        let gist = try Harness.fixtureCopy()
        for setup in [Self.track, SessionCommandTests.add] { _ = h.cli(setup, gist: gist) }
        #expect(h.cli(["session", "progress", "EC4207/10-28", "05_Matchings.pdf"], gist: gist).code == Exit.usage.rawValue)

        #expect(h.cli(["session", "progress", "EC4207/10-28", "Problems.pdf:1-2", "05_Matchings.pdf:12-3"], gist: gist).code != 0)
        #expect(try h.file(GISTStore(url: gist)).sessions.first { $0.id == SessionCommandTests.id }?.materials.isEmpty == true)
        #expect(h.cli(["session", "progress", "EC4207/10-28", "05_Matchings.pdf:3-12"], gist: gist).code == 0)
        #expect(h.cli(["session", "show", "EC4207/10-28"], gist: gist).out.contains("05_Matchings.pdf p.3-12"))
    }

    @Test func sessionWrapUp() throws {
        try h.expectSame(
            ["session", "wrap-up", "EC4207/10-28", "05_Matchings.pdf:3-12", "--unit", "매칭", "--attendance", "late"],
            setup: [Self.track, SessionCommandTests.add, Self.addUnit]
        ) { gist in
            SessionWrapUp(
                course: course, session: SessionCommandTests.id,
                ranges: [SessionMaterial(materialId: try material(gist, "05_Matchings.pdf"), firstPage: 3, lastPage: 12)],
                units: .set([Self.unit]), attendance: .set(.late))
        }
        let gist = try Harness.fixtureCopy()
        for setup in [Self.track, SessionCommandTests.add, Self.addUnit] { _ = h.cli(setup, gist: gist) }
        #expect(h.cli(["session", "wrap-up", "EC4207/10-28", "--unit", "매칭", "--attendance", "absent"], gist: gist).code == 0)

        #expect(try h.file(GISTStore(url: gist)).sessions.first { $0.id == SessionCommandTests.id }?.isWrappedUp == false)

        #expect(h.cli(["session", "wrap-up", "EC4207/10-28", "--date", "2026-10-27 19:00"], gist: gist).code == 0)
        let f = try h.file(GISTStore(url: gist))
        let s = try #require(f.sessions.first { $0.id == SessionCommandTests.id })
        #expect(s.isWrappedUp)
        #expect(f.unitIds(of: s) == [Self.unit])
        let entry = try #require(f.attendance.first { $0.sessionId == s.id })
        #expect(entry.state == .absent)

        #expect(h.cli(["session", "wrap-up", "EC4207/10-27", "--attendance", "absent"], gist: gist).code == 0)
        #expect(try h.file(GISTStore(url: gist)).attendance.filter { $0.sessionId == s.id }.map(\.id) == [entry.id])
    }

    @Test func sessionWrapUpUnlinks() throws {
        let linked = ["material", "link", "EC4207/05_Matchings.pdf", "10-28", "--pages", "3-12"]
        let setup = [Self.track, SessionCommandTests.add, linked]
        try h.expectSame(["session", "wrap-up", "EC4207/10-28", "Problems.pdf:7", "--unlink", "05_Matchings.pdf"], setup: setup) { gist in
            SessionWrapUp(
                course: course, session: SessionCommandTests.id,
                ranges: [SessionMaterial(materialId: try material(gist, "Study/Problems.pdf"), firstPage: 7, lastPage: 7)],
                unlinked: [try material(gist, "05_Matchings.pdf")])
        }
        let gist = try Harness.fixtureCopy()
        for line in setup { _ = h.cli(line, gist: gist) }
        #expect(h.cli(["session", "wrap-up", "EC4207/10-28", "--unlink", "05_Matchings.pdf"], gist: gist).code == 0)
        let store = GISTStore(url: gist)
        let slides = try material(store, "05_Matchings.pdf")
        let f = try h.file(store)
        #expect(f.sessions.first { $0.id == SessionCommandTests.id }?.materials.isEmpty == true)
        #expect(f.materials.first { $0.id == slides }?.sessionIds.contains(SessionCommandTests.id) == false)
    }

    @Test func wrapUpDuringTheClassCountsOnlyAfterARecording() throws {
        let gist = try Harness.fixtureCopy()
        let id = UUID(uuidString: "A0000000-0000-4000-8000-0000000000F1")!
        #expect(h.cli(["session", "add", "EC4207", "--date", "2026-10-28 09:30", "--id", id.uuidString], gist: gist).code == 0)
        let wrapped = { try h.file(GISTStore(url: gist)).sessions.first { $0.id == id }?.isWrappedUp }
        try h.direct(SessionWrapUp(course: course, session: id, attendance: .set(.present)), gist: gist)
        #expect(try wrapped() == false)
        #expect(try !h.file(GISTStore(url: gist)).recordings.contains { $0.sessionId == id })
        try h.direct(SessionWrapUp(course: course, session: id, attendance: .set(.present), recorded: true), gist: gist)
        #expect(try wrapped() == true)
    }

    @Test func linkUnit() throws {
        try h.expectSame(["material", "link-unit", "EC4207/05_Matchings.pdf", "매칭"], setup: [Self.track, Self.addUnit]) { gist in
            MaterialLinkUnit(course: course, material: try material(gist, "05_Matchings.pdf"), unit: Self.unit, linked: true)
        }
    }

    @Test func linkExam() throws {
        try h.expectSame(["material", "link-exam", "EC4207/Problems.pdf", "Midterm"], setup: [Self.track, Self.addExam]) { gist in
            MaterialLinkExam(course: course, material: try material(gist, "Study/Problems.pdf"), exam: Self.exam, linked: true)
        }
    }

    @Test func newFile() throws {
        try h.expectSame(["material", "new", "EC4207", "Assignments/HW03", "hw3.tex"], setup: [Self.track]) { _ in
            MaterialNew(course: course, folder: "Assignments/HW03", name: "hw3.tex")
        }
    }

    @Test func statusOfSeveralNeedsConfirmation() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        #expect(
            h.cli(["material", "status", "ignored", "EC4207/Seating.pdf", "Guideline.pdf"], gist: gist).code
                == Exit.needsConfirmation.rawValue)
        try h.expectSame(["material", "status", "ignored", "EC4207/Seating.pdf", "Guideline.pdf", "--yes"], setup: [Self.track]) { gist in
            MaterialStatusSet(
                course: course, status: .ignored, materials: [try material(gist, "Seating.pdf"), try material(gist, "Guideline.pdf")])
        }
    }

    @Test func kindOfSeveralNeedsConfirmation() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        #expect(
            h.cli(["material", "kind", "submission", "EC4207/Seating.pdf", "Guideline.pdf"], gist: gist).code
                == Exit.needsConfirmation.rawValue)
        try h.expectSame(["material", "kind", "submission", "EC4207/Seating.pdf", "Guideline.pdf", "--yes"], setup: [Self.track]) { gist in
            MaterialKindSet(
                course: course, kind: .submission, materials: [try material(gist, "Seating.pdf"), try material(gist, "Guideline.pdf")])
        }
    }

    @Test func relink() throws {
        try h.expectSame(["material", "relink", "EC4207/Seating.pdf", "Exams/Midterm/Guideline.pdf"], setup: [Self.track]) { gist in
            let store = try ActionContext(gist: gist, device: h.device).store(course)
            return MaterialRelink(
                course: course, material: try material(gist, "Seating.pdf"),
                file: store.url.appending(path: "Exams/Midterm/Guideline.pdf").path)
        }
    }

    @Test func writeText() throws {
        let text = "\\documentclass{article}\n"
        let file = try scratch("Problems.tex", text)
        try h.expectSame(["material", "write", "EC4207/Problems.tex", "--file", file], setup: [Self.track]) { gist in
            MaterialWrite(course: course, material: try material(gist, "Problems.tex"), text: text)
        }
    }

    @Test func writeRefusesAStaleHash() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        let file = try scratch("Problems.tex", "x")
        #expect(
            h.cli(["material", "write", "EC4207/Problems.tex", "--file", file, "--expect", "00"], gist: gist).code == Exit.conflict.rawValue
        )
    }

    @Test func writeTakesTheHashShowReadsNow() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        let tex = gist.appending(path: "2026-3/EC4207 그래프 이론/Study/Problems.tex")
        try "% 다른 기기에서 고침\n".write(to: tex, atomically: true, encoding: .utf8)
        let shown = try #require(
            try JSONSerialization.jsonObject(with: Data(h.cli(["material", "show", "EC4207/Problems.tex", "--json"], gist: gist).out.utf8))
                as? [String: Any])
        #expect(shown["text"] as? String == "% 다른 기기에서 고침\n" && shown["path"] as? String == "Study/Problems.tex")
        let hash = try #require(shown["contentHash"] as? String)
        let file = try scratch("Problems.tex", "x")
        #expect(h.cli(["material", "write", "EC4207/Problems.tex", "--file", file, "--expect", hash], gist: gist).code == 0)
        #expect(try String(contentsOf: tex, encoding: .utf8) == "x")
    }

    @Test func showReportsTheFormat() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        let pdf = try #require(
            try JSONSerialization.jsonObject(with: Data(h.cli(["material", "show", "EC4207/Seating.pdf", "--json"], gist: gist).out.utf8))
                as? [String: Any])
        #expect(pdf["format"] as? String == "pdf" && pdf["text"] == nil)
        let tex = try #require(
            try JSONSerialization.jsonObject(with: Data(h.cli(["material", "show", "EC4207/Problems.tex", "--json"], gist: gist).out.utf8))
                as? [String: Any])
        #expect(tex["format"] as? String == "tex" && tex["text"] != nil)
        #expect(h.cli(["material", "show", "EC4207/Seating.pdf"], gist: gist).out.contains("pdf"))
    }

    @Test
    func buildTex() throws {
        let write = [
            "material", "write", "EC4207/Problems.tex", "--file",
            try scratch("Problems.tex", "\\documentclass{article}\n\\begin{document}\nHi\n\\end{document}\n"),
        ]
        try h.expectSame(["material", "build", "EC4207/Problems.tex", "--overwrite"], setup: [Self.track, write]) { gist in
            MaterialBuild(course: course, material: try material(gist, "Problems.tex"), overwrite: true)
        }
    }

    @Test func untrack() throws {
        try h.expectSame(["material", "untrack", "EC4207/Seating.pdf"], setup: [Self.track]) { gist in
            MaterialUntrack(course: course, material: try material(gist, "Seating.pdf"))
        }
    }

    @Test func importCopiesAndLinks() throws {
        let file = try scratch("Coloring.pdf", "pdf")
        try h.expectSame(
            ["material", "import", "EC4207", file, "--folder", "Lectures", "--session", "10-28"],
            setup: [Self.track, SessionCommandTests.add]
        ) { _ in
            MaterialImport(course: course, items: [ImportItem(file: file, folder: "Lectures", session: SessionCommandTests.id)])
        }
    }

    @Test func moveNeedsConfirmation() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        #expect(
            h.cli(["material", "mv", "EC4207/Seating.pdf", "Exams/Midterm/자리.pdf"], gist: gist).code == Exit.needsConfirmation.rawValue)
        try h.expectSame(["material", "mv", "EC4207/Seating.pdf", "Exams/Midterm/자리.pdf", "--yes"], setup: [Self.track]) { gist in
            MaterialMove(course: course, material: try material(gist, "Seating.pdf"), to: "Exams/Midterm/자리.pdf")
        }
    }

    @Test func trash() throws {
        try h.expectSame(["material", "rm", "EC4207/Seating.pdf", "--yes"], setup: [Self.track]) { gist in
            MaterialTrash(course: course, material: try material(gist, "Seating.pdf"))
        }
    }

    // MARK: Cleanup

    static let move = PlannedMove(from: "2026-3/EC4207 그래프 이론/Exams/Midterm/Seating.pdf", to: "2026-3/EC4207 그래프 이론/Exams/Midterm/Seat.pdf")

    func planFile() throws -> String {
        let url = URL(filePath: try scratch("plan.json", ""))
        try StoredDocument(new: CleanupPlan(moves: [Self.move], skipped: [])).write(to: url)
        return url.path
    }

    @Test func cleanupApply() throws {
        let backup = FileManager.default.temporaryDirectory.appending(path: "folio-cli-backup-\(UUID().uuidString)").path
        try h.expectSame(["cleanup", "apply", "--plan", try planFile(), "--backup", backup, "--yes"]) { _ in
            CleanupApply(moves: [Self.move])
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: backup).count == 1)
    }

    @Test func cleanupApplyLinksMovedFiles() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        _ = h.cli(Self.addExam, gist: gist)
        let store = GISTStore(url: gist)
        let before = try material(store, "Exercises/Exercise 1.pdf")
        let ec = "2026-3/EC4207 그래프 이론"
        try h.direct(
            CleanupApply(moves: [
                PlannedMove(from: "\(ec)/Exercises/Exercise 1.pdf", to: "\(ec)/Study/Exercise 1.pdf", exam: "Midterm"),
                PlannedMove(from: "\(ec)/Exams/Midterm/Seating.pdf", to: "\(ec)/Inherited/Seating.pdf", kind: .pastExam),
            ]), gist: gist)
        let f = try h.file(store)
        let study = try #require(f.materials.first { $0.path == "Study/Exercise 1.pdf" })
        #expect(study.id == before && study.examIds == [Self.exam] && study.role == .study)
        #expect(f.materials.first { $0.path == "Inherited/Seating.pdf" }.map { ($0.kind, $0.role) }! == (.pastExam, .inherited))
        #expect(f.materials(for: try #require(f.exams.first { $0.id == Self.exam })).map(\.path).contains("Study/Exercise 1.pdf"))
    }

    @Test func cleanupApplyNotesLinksToMissingExams() throws {
        let gist = try Harness.fixtureCopy()
        _ = h.cli(Self.track, gist: gist)
        let ec = "2026-3/EC4207 그래프 이론"
        let ctx = ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now)
        try CleanupApply(moves: [PlannedMove(from: "\(ec)/Exercises/Exercise 1.pdf", to: "\(ec)/Study/Exercise 1.pdf", exam: "Quiz9")]).run(
            ctx)
        #expect(ctx.notes.contains { $0.contains("Study/Exercise 1.pdf") && $0.contains("Quiz9") })
        #expect(try h.file(GISTStore(url: gist)).materials.first { $0.path == "Study/Exercise 1.pdf" }?.examIds == [])
    }

    @Test func cleanupRemovesEmptyExamFolders() throws {
        let gist = try Harness.fixtureCopy()
        let empty = "2026-3/EC4207 그래프 이론/Exams/Quiz1"
        try FileManager.default.createDirectory(at: gist.appending(path: empty), withIntermediateDirectories: true)
        try h.direct(CleanupApply(moves: [], removals: [empty]), gist: gist)
        #expect(!FileManager.default.fileExists(atPath: gist.appending(path: empty).path))
        try h.direct(CleanupUndo(batch: try MoveJournal.records(in: gist).first!.batch), gist: gist)
        #expect(FileManager.default.fileExists(atPath: gist.appending(path: empty).path))
    }

    @Test func cleanupUndo() throws {
        let (a, b) = (try Harness.fixtureCopy(), try Harness.fixtureCopy())
        let batch = { (gist: URL) in try MoveJournal.records(in: gist).first!.batch }
        try h.direct(CleanupApply(moves: [Self.move]), gist: a)
        try h.direct(CleanupApply(moves: [Self.move]), gist: b)
        #expect(h.cli(["cleanup", "undo", try batch(a).uuidString], gist: a).code == Exit.needsConfirmation.rawValue)
        #expect(h.cli(["cleanup", "undo", try batch(a).uuidString, "--yes"], gist: a).code == 0)
        try h.direct(CleanupUndo(batch: try batch(b)), gist: b)
        let (fa, fb) = (try Harness.files(a), try Harness.files(b))
        #expect(fa.keys.sorted() == fb.keys.sorted())
        #expect(fa.keys.contains { $0.hasSuffix("Midterm/Seating.pdf") })
        for (path, data) in fa { #expect(Harness.canonical(fb[path]) == Harness.canonical(data), "\(path)") }
    }

    // MARK: Notes

    @Test func noteAdd() throws {
        let id = UUID(uuidString: "A0000000-0000-4000-8000-0000000000E1")!
        try h.expectSame(["note", "add", "EC4207", "매칭 정리", "--kind", "topic", "--id", id.uuidString]) { _ in
            NoteAdd(id: id, course: course, title: "매칭 정리", kind: .unit)
        }
    }

    @Test func noteWrite() throws {
        let text = "# 09-08(화) 매칭\n\n고쳐 씀\n"
        try h.expectSame(["note", "write", "EC4207/09-08", "--file", try scratch("note.md", text)]) { _ in
            NoteWrite(course: course, note: "Notes/09-08(화) 매칭.md", text: text)
        }
    }

    @Test func noteEdit() throws {
        try h.expectSame([
            "note", "edit", "EC4207/09-08", "--old", "Matching", "--new", "매칭", "--old", "pairwise", "--new", "서로",
            "--append", "질문",
        ]) { _ in
            NoteEdit(
                course: course, note: "Notes/09-08(화) 매칭.md",
                replacements: [.init(old: "Matching", new: "매칭"), .init(old: "pairwise", new: "서로")], append: "질문")
        }
        let gist = try Harness.fixtureCopy()
        #expect(h.cli(["note", "edit", "EC4207/09-08", "--old", "Matching"], gist: gist).code == Exit.usage.rawValue)
        #expect(h.cli(["note", "edit", "EC4207/09-08", "--old", "없는 글", "--new", "x"], gist: gist).code == Exit.conflict.rawValue)
    }

    func drop(_ gist: URL, _ name: String, _ text: String) throws {
        let store = try ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now).store(course)
        try text.write(to: store.url.appending(path: "Notes/\(name)"), atomically: true, encoding: .utf8)
    }

    @Test func noteAdopt() throws {
        try h.expectSame(["note", "adopt", "EC4207/바깥"], prepare: { try drop($0, "바깥.md", "# 바깥에서 만든 노트\n") }) { _ in
            NoteAdopt(course: course, note: "Notes/바깥.md")
        }
    }

    @Test
    func noteBuild() throws {
        let tex = "\\documentclass{article}\n\\begin{document}\nHi\n\\end{document}\n"
        let id = UUID()
        let prepare = { (gist: URL) in
            try NoteAdd(id: id, course: course, title: "증명", format: .tex).run(
                ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now))
            try drop(gist, "증명.tex", tex)
        }
        try h.expectSame(["note", "build", "EC4207/증명"], prepare: prepare) { _ in
            NoteBuild(course: course, note: "Notes/증명.tex")
        }
    }

    @Test func noteMigrate() throws {
        let text = "---\nid: 0a1b2c3d-0000-4000-8000-000000000001\nkind: review\ntags: [그래프]\nauthor: 나\n---\n\n# 예전\n"
        try h.expectSame(["note", "migrate", "EC4207"], prepare: { try drop($0, "예전.md", text) }) { _ in
            NoteMigrate(course: course)
        }
    }

    @Test func noteRetitle() throws {
        let setup = [
            SessionCommandTests.add, ["note", "mv", "EC4207/09-08", "2주차-1", "--yes"],
            ["note", "link", "EC4207/2주차-1", "--kind", "rough", "--session", "10-28"],
        ]
        try h.expectSame(["note", "retitle", "EC4207", "--yes"], setup: setup) { _ in
            NoteRetitleSessions(course: course)
        }
    }

    @Test func noteLink() throws {
        try h.expectSame(["note", "link", "EC4207/09-08", "--kind", "review", "--session", "10-28"], setup: [SessionCommandTests.add]) {
            _ in
            NoteLink(course: course, note: Self.noteID, kind: .review, session: SessionCommandTests.id)
        }
    }

    static let laterSession = UUID(uuidString: "A0000000-0000-4000-8000-000000000002")!
    static let reviewSetup = [
        SessionCommandTests.add, ["session", "add", "EC4207", "--date", "2026-10-30 10:30", "--id", laterSession.uuidString],
        ["note", "link", "EC4207/09-08", "--kind", "review", "--session", "10-28"],
    ]

    @Test func noteLinkSessions() throws {
        try h.expectSame(["note", "link-sessions", "EC4207/09-08", "10-28", "10-30"], setup: Self.reviewSetup) { _ in
            NoteLinkSessions(course: course, note: Self.noteID, sessions: [SessionCommandTests.id, Self.laterSession])
        }
    }

    @Test func noteUnlinkSession() throws {
        try h.expectSame(["note", "unlink-session", "EC4207/09-08", "10-28"], setup: Self.reviewSetup) { _ in
            NoteUnlinkSession(course: course, note: Self.noteID, session: SessionCommandTests.id)
        }
    }

    @Test func noteRemove() throws {
        let gist = try Harness.fixtureCopy()
        #expect(h.cli(["note", "rm", "EC4207/09-08"], gist: gist).code == Exit.needsConfirmation.rawValue)
        try h.expectSame(["note", "rm", "EC4207/09-08", "--yes"]) { _ in NoteRemove(course: course, note: "Notes/09-08(화) 매칭.md") }
    }

    @Test func noteMove() throws {
        let gist = try Harness.fixtureCopy()
        #expect(h.cli(["note", "mv", "EC4207/09-08", "정리/매칭"], gist: gist).code == Exit.needsConfirmation.rawValue)
        try h.expectSame(["note", "mv", "EC4207/09-08", "정리/매칭", "--yes"]) { _ in
            NoteMove(course: course, note: "Notes/09-08(화) 매칭.md", to: "정리/매칭")
        }
    }

    // MARK: Cards and problems

    static func addCards(_ file: String) -> [String] { ["card", "add", "EC4207", "--file", file] }

    @Test func cardAdd() throws {
        let file = try cardsFile()
        let cards = try JSONDecoder.folio.decode([StudyCard].self, from: Data(contentsOf: URL(filePath: file)))
        try h.expectSame(Self.addCards(file), setup: [Self.addUnit]) { _ in CardSave(course: course, cards: cards) }
    }

    @Test func cardRemove() throws {
        try h.expectSame(["card", "rm", "EC4207/매칭", "최대 매칭의 정의", "--yes"], setup: [Self.addUnit, Self.addCards(try cardsFile())]) {
            _ in CardRemove(course: course, unit: Self.unit, card: Self.card)
        }
    }

    @Test func cardFlip() throws {
        try h.expectSame(["card", "flip", "EC4207/매칭", "최대 매칭의 정의", "--unknown"], setup: [Self.addUnit, Self.addCards(try cardsFile())]) {
            _ in CardFlip(course: course, unit: Self.unit, card: Self.card, known: false)
        }
    }

    // 답을 되돌리려면 오늘 넘긴 답이 있어야 한다. 넘긴 적이 없는 카드에서는 규칙 위반으로 끝난다.
    @Test func cardUnflip() throws {
        let flipped = ["card", "flip", "EC4207/매칭", "최대 매칭의 정의", "--unknown"]
        try h.expectSame(["card", "unflip", "EC4207/매칭", "최대 매칭의 정의"], setup: [Self.addUnit, Self.addCards(try cardsFile()), flipped]) {
            _ in CardUnflip(course: course, unit: Self.unit, card: Self.card)
        }
        let gist = try Harness.fixtureCopy()
        for line in [Self.addUnit, Self.addCards(try cardsFile())] { #expect(h.cli(line, gist: gist).code == 0) }
        let refused = h.cli(["card", "unflip", "EC4207/매칭", "최대 매칭의 정의"], gist: gist)
        #expect(refused.code == Exit.rule.rawValue && refused.err.contains("되돌릴 답이 없습니다"))
    }

    @Test func cardAddTiesCardsToANote() throws {
        let file = try noteCardsFile()
        let cards = try noteCards()
        try h.expectSame(Self.addCards(file) + ["--note", "09-08"], setup: [Self.addUnit]) { _ in
            CardSave(course: course, cards: cards, note: Self.noteID)
        }
        let gist = try Harness.fixtureCopy()
        for line in [Self.addUnit, Self.addCards(file) + ["--note", "09-08"]] { #expect(h.cli(line, gist: gist).code == 0) }
        let saved = try GISTStore(url: gist).courseStores().first { $0.url.lastPathComponent == "EC4207 그래프 이론" }?
            .loadCards(unit: Self.unit).model.cards
        #expect(saved?.map(\.noteId) == [Self.noteID, Self.noteID] && saved?.map(\.noteSection) == ["Definition", nil])
        #expect(saved?.map(\.kind) == [.flip, .trueFalse] && saved?.last?.answer == false)

        // 노트로 거른 목록은 형식, 답, 노트와 절을 보인다.
        let listed = h.cli(["card", "list", "EC4207", "--note", "09-08"], gist: gist)
        #expect(listed.code == 0, "\(listed.err)")
        #expect(listed.out.contains("TF") && listed.out.contains("거짓 · ") && listed.out.contains("› Definition"))
        let json = h.cli(["card", "list", "EC4207", "--note", "09-08", "--json"], gist: gist)
        let decoded = try JSONDecoder.folio.decode([StudyCard].self, from: Data(json.out.utf8))
        #expect(decoded.map(\.id) == [Self.card, Self.claim])
        #expect(h.cli(["card", "list", "EC4207", "--note", "없는 노트"], gist: gist).code == Exit.notFound.rawValue)
    }

    @Test func cardFlipRecordsThePickedAnswer() throws {
        let setup = [Self.addUnit, Self.addCards(try noteCardsFile())]
        try h.expectSame(["card", "flip", "EC4207/매칭", "극대 매칭은 최대 매칭이다", "--answer", "true"], setup: setup) { _ in
            CardFlip(course: course, unit: Self.unit, card: Self.claim, answer: true)
        }
        let gist = try Harness.fixtureCopy()
        for line in setup { #expect(h.cli(line, gist: gist).code == 0) }
        // 참거짓 카드는 고른 답이 있어야 하고, 앞뒤 카드는 답을 받지 않는다.
        #expect(h.cli(["card", "flip", "EC4207/매칭", "극대 매칭은 최대 매칭이다"], gist: gist).code == Exit.usage.rawValue)
        #expect(h.cli(["card", "flip", "EC4207/매칭", "최대 매칭의 정의", "--answer", "false"], gist: gist).code == Exit.usage.rawValue)
    }

    @Test func problemSetAdd() throws {
        try h.expectSame(Self.addSet) { _ in ProblemSetAdd(id: Self.set, course: course, title: "Exercise 1", numbers: ["1", "3a"]) }
        let gist = try Harness.fixtureCopy()
        #expect(h.cli(Self.addSet, gist: gist).code == 0)
        let set = try #require(try h.file(GISTStore(url: gist)).problemSets.first { $0.id == Self.set })
        #expect(set.title == "Exercise 1" && set.source == .exercise && set.problems.map(\.number) == ["1", "3a"])
    }

    @Test func problemSetSet() throws {
        try h.expectSame(["problem-set", "set", "EC4207/Exercise 1", "--source", "past_exam", "--title", "2022 중간"], setup: [Self.addSet]) {
            _ in ProblemSetSet(course: course, set: Self.set, title: .set("2022 중간"), source: .set(.pastExam))
        }
    }

    @Test func problemSave() throws {
        let problems = [Problem(number: "4", text: "Hall 정리를 증명하시오.")]
        let file = try scratch("problems.json", String(bytes: try JSONEncoder.folio.encode(problems), encoding: .utf8) ?? "")
        try h.expectSame(["problem", "save", "EC4207/Exercise 1", "--file", file], setup: [Self.addSet]) { _ in
            ProblemSave(course: course, set: Self.set, problems: problems)
        }
    }

    @Test func problemCollect() throws {
        try h.expectSame(["problem", "collect", "EC4207", "--set", "EC4207/Exercise 1"], setup: [Self.addSet]) { _ in
            ProblemCollectionBuild(course: course, sets: [Self.set])
        }
    }

    // `folio run`과 MCP 도구도 명령과 같은 액션을 같은 컨텍스트로 돌리므로 다시 그린 그림을 그려 넣는다. 전에는 손으로 쓴
    // 명령만 그림을 그려 넘겨서, `folio run`으로 만든 문제집은 그림 없이 만들어지고도 성공으로 보였다. 테스트는 메인 스레드가
    // 아니라서 WebKit이 그리지 못한다. 그리려 했다는 것을 그리지 못했다는 알림으로 본다.
    @Test func runDrawsACollectionsArtLikeTheCommand() throws {
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 20"><rect class="ink" width="20" height="20"/></svg>"#
        let input = #"{"course":"EC4207","sets":["Exercise 1"]}"#
        for args in [["problem", "collect", "EC4207", "--set", "EC4207/Exercise 1"], ["run", "problem", "collect", "--input", input]] {
            let gist = try Harness.fixtureCopy()
            try h.direct(
                ProblemSetAdd(id: Self.set, course: course, title: "Exercise 1", problems: [Problem(number: "1", text: "Prove it.")]),
                gist: gist)
            try h.direct(ProblemFigureWrite(course: course, set: Self.set, number: "1", figure: svg), gist: gist)
            let made = h.cli(args + ["--json"], gist: gist)
            #expect(made.code == 0, "\(args): \(made.err)")
            #expect(Thread.isMainThread || made.out.contains("그림을 그리지 못한 항목이 1개") && made.out.contains("Exercise 1 1"), "\(made.out)")
        }
    }

    @Test func problemFigure() throws {
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 20"><rect class="ink" width="20" height="20"/></svg>"#
        let url = FileManager.default.temporaryDirectory.appending(path: "folio-cli-\(UUID().uuidString).svg")
        try svg.write(to: url, atomically: true, encoding: .utf8)
        // 그림 파일 이름이 문제 ID라서 문제를 같은 ID로 만든다.
        let one = uuid("A0000000-0000-4000-8000-0000000000F2")
        let added: (URL) throws -> Void = { gist in
            try h.direct(
                ProblemSetAdd(id: Self.set, course: course, title: "Exercise 1", problems: [Problem(id: one, number: "1")]), gist: gist)
        }
        try h.expectSame(["problem", "figure", "EC4207/Exercise 1", "1", "--figure", url.path], prepare: added) { _ in
            ProblemFigureWrite(course: course, set: Self.set, number: "1", figure: svg)
        }
    }

    static let attempt = uuid("A0000000-0000-4000-8000-0000000000F1")

    @Test func problemVerdict() throws {
        let solved: (URL) throws -> Void = { gist in
            try h.direct(ProblemSetAdd(id: Self.set, course: course, title: "Exercise 1", numbers: ["1"]), gist: gist)
            let problem = try #require(try h.file(GISTStore(url: gist)).problemSets.first?.problems.first?.id)
            try h.direct(ProblemSolve(id: Self.attempt, course: course, set: Self.set, problem: problem, verdict: .wrong), gist: gist)
        }
        try h.expectSame(["problem", "verdict", "EC4207", Self.attempt.uuidString, "correct"], prepare: solved) { _ in
            ProblemVerdict(course: course, attempt: Self.attempt.uuidString, verdict: .correct)
        }
    }

    @Test func materialViewed() throws {
        try h.expectSame(["material", "viewed", "EC4207/Lectures/05_Matchings.pdf", "7"], setup: [Self.track]) { gist in
            let material = try #require(try h.file(gist).materials.first { $0.path == "Lectures/05_Matchings.pdf" }?.id)
            return MaterialViewed(course: course, material: material, page: 7)
        }
    }

    static func examWithScope(_ gist: URL, _ h: Harness) throws {
        try h.direct(UnitAdd(id: unit, course: Harness.graphTheory, title: "매칭"), gist: gist)
        try h.direct(
            ExamAdd(id: exam, course: Harness.graphTheory, title: "Midterm", start: h.now.addingTimeInterval(7 * 86_400), scope: [unit]),
            gist: gist)
    }

    @Test func examPlanMake() throws {
        try h.expectSame(
            ["exam", "plan", "make", "EC4207/Midterm"], prepare: { try Self.examWithScope($0, h) },
            { _ in
                ExamPlanMake(course: course, exam: Self.exam)
            })
    }

    @Test func examPlanMove() throws {
        let item = uuid("A0000000-0000-4000-8000-0000000000F2")
        let planned: (URL) throws -> Void = { gist in
            try Self.examWithScope(gist, h)
            try h.direct(ExamPlanAdd(id: item, course: course, exam: Self.exam, title: "정리", day: ymd("2026-10-30")), gist: gist)
        }
        try h.expectSame(["exam", "plan", "move", "EC4207/Midterm", "정리", "--day", "2026-10-31"], prepare: planned) { _ in
            ExamPlanMove(course: course, exam: Self.exam, items: [item], day: ymd("2026-10-31"))
        }
    }

    // 시험은 지금(10/28)의 이레 뒤라 10/30의 항목을 하루 미루거나 오늘로 앞당길 수 있다.
    @Test func examPlanPostponeAndAdvance() throws {
        let item = uuid("A0000000-0000-4000-8000-0000000000F2")
        let planned: (URL) throws -> Void = { gist in
            try Self.examWithScope(gist, h)
            try h.direct(ExamPlanAdd(id: item, course: course, exam: Self.exam, title: "정리", day: ymd("2026-10-30")), gist: gist)
        }
        try h.expectSame(["exam", "plan", "postpone", "EC4207/Midterm", "정리"], prepare: planned) { _ in
            ExamPlanPostpone(course: course, exam: Self.exam, items: [item])
        }
        try h.expectSame(["exam", "plan", "advance", "EC4207/Midterm", "정리"], prepare: planned) { _ in
            ExamPlanAdvance(course: course, exam: Self.exam, items: [item])
        }
    }

    @Test func examPlanRestore() throws {
        let note = uuid("A0000000-0000-4000-8000-0000000000F3")
        let item = uuid("A0000000-0000-4000-8000-0000000000F4")
        let removed: (URL) throws -> Void = { gist in
            try Self.examWithScope(gist, h)
            try h.direct(NoteAdd(id: note, course: course, title: "기말 01 매칭", kind: .unit, units: [Self.unit]), gist: gist)
            let ctx = ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now)
            try ctx.edit(course) { f in
                guard let i = f.exams.firstIndex(where: { $0.id == Self.exam }) else { return }
                f.exams[i].plan = [ExamPlanItem(id: item, day: ymd("2026-10-30"), target: .note(note, .solve), edited: true)]
            }
            try h.direct(ExamPlanRemove(course: course, exam: Self.exam, items: [item]), gist: gist)
        }
        try h.expectSame(["exam", "plan", "restore", "EC4207/Midterm", "기말 01 매칭 문제풀이", "--day", "2026-10-31"], prepare: removed) { _ in
            ExamPlanRestore(course: course, exam: Self.exam, items: [item], day: ymd("2026-10-31"))
        }
        // `folio run`과 MCP의 `action_run`은 손 명령을 거치지 않고 이름을 찾는다.
        let input = #"{"course":"EC4207","exam":"Midterm","items":["기말 01 매칭 문제풀이"],"day":"2026-10-31"}"#
        try h.expectSame(["run", "exam", "plan", "restore", "--input", input], prepare: removed) { _ in
            ExamPlanRestore(course: course, exam: Self.exam, items: [item], day: ymd("2026-10-31"))
        }
    }

    @Test func examPlanJoinSplitAndRename() throws {
        let unit = uuid("A0000000-0000-4000-8000-0000000000E1")
        let notes = ["기말 01 매칭", "기말 02 채색"].enumerated().map { (uuid("A0000000-0000-4000-8000-0000000000E\(2 + $0.offset)"), $0.element) }
        let items = notes.indices.map { uuid("A0000000-0000-4000-8000-0000000000E\(5 + $0)") }
        let planned: (URL) throws -> Void = { gist in
            try Self.examWithScope(gist, h)
            try h.direct(UnitAdd(id: unit, course: course, title: "정리 노트 단원"), gist: gist)
            try h.direct(ExamScope(course: course, exam: Self.exam, unit: unit), gist: gist)
            for (id, title) in notes {
                try h.direct(NoteAdd(id: id, course: course, title: title, kind: .unit, units: [unit]), gist: gist)
            }
            let ctx = ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now)
            try ctx.edit(course) { f in
                guard let i = f.exams.firstIndex(where: { $0.id == Self.exam }) else { return }
                f.exams[i].plan = zip(items, notes).map {
                    ExamPlanItem(id: $0, day: ymd("2026-10-30"), target: .note($1.0, .solve), edited: true)
                }
            }
        }
        try h.expectSame(["exam", "plan", "join", "EC4207/Midterm"] + notes.map { $0.1 + " 문제풀이" }, prepare: planned) { _ in
            ExamPlanJoin(course: course, exam: Self.exam, items: items)
        }
        let joined: (URL) throws -> Void = { gist in
            try planned(gist)
            try h.direct(ExamPlanJoin(course: course, exam: Self.exam, items: items), gist: gist)
        }
        try h.expectSame(["exam", "plan", "split", "EC4207/Midterm", "기말 02 채색 문제풀이"], prepare: joined) { _ in
            ExamPlanSplit(course: course, exam: Self.exam, item: items[1])
        }
        try h.expectSame(
            ["exam", "plan", "rename", "EC4207/Midterm"] + notes.map { $0.1 + " 문제풀이" } + ["--title", "퀴즈 대비"], prepare: planned
        ) { _ in
            ExamPlanRename(course: course, exam: Self.exam, items: items, title: "퀴즈 대비")
        }
        try h.expectSame(
            ["exam", "plan", "order", "EC4207/Midterm", "기말 02 채색 문제풀이", "--before", "기말 01 매칭 문제풀이"], prepare: planned
        ) { _ in
            ExamPlanOrder(course: course, exam: Self.exam, items: [items[1]], before: items[0])
        }
        // 한 노트의 두 단계가 같은 날에 있다.
        let read = uuid("A0000000-0000-4000-8000-0000000000E7")
        let staged: (URL) throws -> Void = { gist in
            try planned(gist)
            let ctx = ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now)
            try ctx.edit(course) { f in
                guard let i = f.exams.firstIndex(where: { $0.id == Self.exam }) else { return }
                f.exams[i].plan.append(ExamPlanItem(id: read, day: ymd("2026-10-30"), target: .note(notes[0].0, .read), edited: true))
            }
        }
        try h.expectSame(["exam", "plan", "detach", "EC4207/Midterm", "기말 01 매칭 문제풀이"], prepare: staged) { _ in
            ExamPlanDetach(course: course, exam: Self.exam, items: [items[0]])
        }
        let detached: (URL) throws -> Void = { gist in
            try staged(gist)
            try h.direct(ExamPlanDetach(course: course, exam: Self.exam, items: [items[0]]), gist: gist)
        }
        let placed = uuid("A0000000-0000-4000-8000-0000000000E8")
        try h.expectSame(
            [
                "exam", "plan", "place", "EC4207/Midterm", "--note", "기말 01 매칭", "--stage", "proof", "--day", "2026-10-30", "--id",
                placed.uuidString,
            ], prepare: planned
        ) { _ in
            ExamPlanPlace(id: placed, course: course, exam: Self.exam, note: notes[0].0, stage: .proof, day: ymd("2026-10-30"))
        }
        try h.expectSame(["exam", "plan", "merge", "EC4207/Midterm", "기말 01 매칭 정독", "기말 01 매칭 문제풀이"], prepare: detached) { _ in
            ExamPlanMerge(course: course, exam: Self.exam, items: [read, items[0]])
        }
    }

    @Test func examPlanMakeWithAPeriod() throws {
        try h.expectSame(
            ["exam", "plan", "make", "EC4207/Midterm", "--start", "2026-10-29", "--end", "2026-11-02", "--after", "mock"],
            prepare: { try Self.examWithScope($0, h) },
            { _ in
                ExamPlanMake(course: course, exam: Self.exam, start: ymd("2026-10-29"), end: ymd("2026-11-02"), after: .mock)
            })
    }

    @Test func problemSetRemove() throws {
        try h.expectSame(["problem-set", "rm", "EC4207/Exercise 1", "--yes"], setup: [Self.addSet]) { _ in
            ProblemSetRemove(course: course, set: Self.set)
        }
    }

    static let midterm = "Inherited/소순범/2024 Midterm.pdf"

    static let midtermID = uuid("A0000000-0000-4000-8000-0000000000F3")

    // 초안 파일 이름이 자료 ID이므로, 두 사본이 같은 파일을 쓰게 등록한 자료의 ID를 정해 둔다.
    func tracked(_ gist: URL) throws {
        try h.direct(MaterialTrack(course: course, assignments: false), gist: gist)
        let ctx = ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now)
        try ctx.edit(course) { file in
            if let i = file.materials.firstIndex(where: { $0.path == Self.midterm }) { file.materials[i].id = Self.midtermID }
        }
    }

    func proposed(_ gist: URL) throws {
        try tracked(gist)
        try h.direct(
            ProblemSetPropose(course: course, material: Self.midtermID, problems: [Problem(number: "1", text: "Hall의 정리를 쓰시오.")]),
            gist: gist)
    }

    @Test func problemSetPropose() throws {
        let problems = [Problem(number: "1", page: 1, text: "Hall의 정리를 쓰시오.")]
        let file = try scratch("drafted.json", String(bytes: try JSONEncoder.folio.encode(problems), encoding: .utf8) ?? "")
        try h.expectSame(
            ["problem-set", "propose", "EC4207/2024 Midterm.pdf", "--file", file], prepare: tracked
        ) { _ in
            ProblemSetPropose(course: course, material: Self.midtermID, problems: problems)
        }
    }

    @Test func problemSetAccept() throws {
        try h.expectSame(["problem-set", "accept", "EC4207/2024 Midterm.pdf", "--title", "2024 중간"], prepare: proposed) { _ in
            ProblemSetAccept(course: course, material: Self.midtermID, title: "2024 중간")
        }
    }

    @Test func problemSetDiscard() throws {
        try h.expectSame(["problem-set", "discard", "EC4207/2024 Midterm.pdf", "--yes"], prepare: proposed) { _ in
            ProblemSetDiscard(course: course, material: Self.midtermID)
        }
    }

    @Test func problemSetLink() throws {
        try h.expectSame(["problem-set", "link", "EC4207/Exercise 1", "3a", "매칭"], setup: [Self.addUnit, Self.addSet]) { _ in
            ProblemLinkUnit(course: course, set: Self.set, number: "3a", unit: Self.unit, linked: true)
        }
    }

    func problemID(_ gist: GISTStore, _ number: String) throws -> UUID {
        try #require(try h.file(gist).problemSets.first { $0.id == Self.set }?.problems.first { $0.number == number }?.id)
    }

    @Test func problemSolve() throws {
        try h.expectSame(["problem", "solve", "EC4207/Exercise 1", "3a", "wrong", "--reason", "concept"], setup: [Self.addSet]) { gist in
            ProblemSolve(course: course, set: Self.set, problem: try problemID(gist, "3a"), verdict: .wrong, reason: .concept)
        }
    }

    @Test func problemRemove() throws {
        try h.expectSame(["problem", "rm", "EC4207/Exercise 1", "3a", "--yes"], setup: [Self.addSet]) { gist in
            ProblemRemove(course: course, set: Self.set, problem: try problemID(gist, "3a"))
        }
    }

    @Test func problemRemoveNamesTheProblemByNumber() throws {
        let gist = try Harness.fixtureCopy()
        #expect(h.cli(Self.addSet, gist: gist).code == 0)
        let store = GISTStore(url: gist)
        let action = ProblemRemove(course: course, set: Self.set, problem: try problemID(store, "3a"))
        let ctx = ActionContext(gist: store, device: h.device, now: h.now)
        #expect(ProblemRemove.spec.render(try #require(ProblemRemove.spec.confirm), action, ctx: ctx).contains("의 3a번을"))
    }

    @Test func unitDone() throws {
        try h.expectSame(["unit", "done", "EC4207/매칭"], setup: [Self.addUnit]) { _ in UnitDone(course: course, unit: Self.unit) }
    }

    // MARK: Booklets

    static let summary = uuid("A0000000-0000-4000-8000-0000000000F3")

    // 매칭 단원에 이은 정리 노트(정리 하나와 그 증명)와, 그 단원의 증명 문제와 풀이 문제다.
    static func summaryNote(_ gist: URL, _ h: Harness) throws {
        try h.direct(UnitAdd(id: unit, course: Harness.graphTheory, title: "매칭"), gist: gist)
        try ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now).editSettings { $0.newNoteMath = .latex }
        try h.direct(
            NoteAdd(
                id: summary, course: Harness.graphTheory, title: "기말 01 매칭", kind: .unit,
                body: "> [!theorem] Hall\n> $|N(S)| \\ge |S|$이면 포화하는 매칭이 있다.\n\n> [!proof]\n> 귀납법으로 보인다.\n", units: [unit]),
            gist: gist)
        try h.direct(
            ProblemSetAdd(
                id: set, course: Harness.graphTheory, title: "Exercise 1",
                problems: [
                    Problem(number: "1", text: "Prove that $G$ has a perfect matching.", unitIds: [unit]),
                    Problem(number: "2", text: "Find a maximum matching.", unitIds: [unit]),
                ]), gist: gist)
    }

    @Test func bookletTheorems() throws {
        let noted: (URL) throws -> Void = { try Self.summaryNote($0, h) }
        try h.expectSame(["booklet", "theorems", "EC4207/기말 01 매칭"], prepare: noted) { _ in
            BookletTheorems(course: course, note: Self.summary)
        }
    }

    static let theoremEnglish = (text: "If $|N(S)| \\ge |S|$, some matching saturates $X$.", name: "Theorem 1 Hall")

    // 정리를 묶음으로 쓰고 영어로 옮긴 글과 노트의 영어 제목을 넣은 정리 노트다. 증명 문제집은 영어 글이 있는 정리만 찍고, 그
    // 노트의 제목도 영어 제목으로 찍는다.
    static func translatedNote(_ gist: URL, _ h: Harness) throws {
        try summaryNote(gist, h)
        try h.direct(BookletTheorems(course: Harness.graphTheory, note: summary), gist: gist)
        try h.direct(BookletTitle(course: Harness.graphTheory, note: summary, title: "Final 01 Matchings"), gist: gist)
        try h.direct(
            ProblemEnglishWrite(
                course: Harness.graphTheory, set: NoteTheorem.setID(note: summary),
                problem: NoteTheorem.problemID(note: summary, name: "Theorem 1 Hall"), name: "Theorem 1 Hall", text: theoremEnglish.text),
            gist: gist)
    }

    @Test func problemEnglish() throws {
        let synced: (URL) throws -> Void = { gist in
            try Self.summaryNote(gist, h)
            try h.direct(BookletTheorems(course: Harness.graphTheory, note: Self.summary), gist: gist)
        }
        let text = try scratch("statement.tex", Self.theoremEnglish.text)
        try h.expectSame(
            ["problem", "english", "EC4207/기말 01 매칭", "Theorem 1 Hall", "--name", "Theorem 1 Hall's Theorem", "--text", text],
            prepare: synced
        ) { _ in
            ProblemEnglishWrite(
                course: course, set: NoteTheorem.setID(note: Self.summary),
                problem: NoteTheorem.problemID(note: Self.summary, name: "Theorem 1 Hall"), name: "Theorem 1 Hall's Theorem",
                text: Self.theoremEnglish.text)
        }
        // 영어 이름이 없으면 받지 않는다.
        let gist = try Harness.fixtureCopy()
        try synced(gist)
        let unnamed = h.cli(["problem", "english", "EC4207/기말 01 매칭", "Theorem 1 Hall", "--text", text], gist: gist)
        #expect(unnamed.code != 0)
        // 증명은 옮기지 않는다. 풀이집에는 노트의 증명을 그대로 찍으므로 --solution은 없는 옵션이다.
        let solved = h.cli(
            ["problem", "english", "EC4207/기말 01 매칭", "Theorem 1 Hall", "--name", "Theorem 1 Hall", "--text", text, "--solution", text],
            gist: gist)
        #expect(solved.code != 0)
        let korean = h.cli(
            ["problem", "english", "EC4207/기말 01 매칭", "Theorem 1 Hall", "--name", "Hall의 정리", "--text", text], gist: gist)
        #expect(korean.code != 0 && korean.err.contains("--name"), "\(korean)")
    }

    @Test func bookletTitle() throws {
        let noted: (URL) throws -> Void = { try Self.summaryNote($0, h) }
        try h.expectSame(["booklet", "title", "EC4207/기말 01 매칭", "Final 01 Matchings"], prepare: noted) { _ in
            BookletTitle(course: course, note: Self.summary, title: "Final 01 Matchings")
        }
        let gist = try Harness.fixtureCopy()
        try Self.summaryNote(gist, h)
        #expect(h.cli(["booklet", "title", "EC4207/기말 01 매칭", "기말 01 Matchings"], gist: gist).code != 0)
        #expect(try h.file(GISTStore(url: gist)).notes.first { $0.id == Self.summary }?.englishTitle == nil)
    }

    @Test func bookletMake() throws {
        let noted: (URL) throws -> Void = { try Self.summaryNote($0, h) }
        let translated: (URL) throws -> Void = { try Self.translatedNote($0, h) }
        try h.expectSame(["booklet", "make", "EC4207/기말 01 매칭", "proof"], prepare: translated) { _ in
            BookletMake(course: course, note: Self.summary, kind: .proof)
        }
        try h.expectSame(["booklet", "make", "EC4207/기말 01 매칭", "solve", "--source", "exercise"], prepare: noted) { _ in
            BookletMake(course: course, note: Self.summary, kind: .solve, sources: [.exercise])
        }
        // 문제가 없는 재료만 켜면 만들지 않는다.
        let gist = try Harness.fixtureCopy()
        try Self.summaryNote(gist, h)
        #expect(h.cli(["booklet", "make", "EC4207/기말 01 매칭", "solve", "--source", "textbook"], gist: gist).code != 0)
        // 영어로 옮기지 않은 정리가 든 증명 문제집은 dry-run에서도 만들지 않고, 옮긴 글을 넣는 명령을 알린다.
        for args in [["booklet", "make", "EC4207/기말 01 매칭", "proof"], ["booklet", "make", "EC4207/기말 01 매칭", "proof", "--dry-run"]] {
            let refused = h.cli(args, gist: gist)
            #expect(refused.code != 0 && refused.err.contains("Theorem 1 Hall") && refused.err.contains("problem english"), "\(refused)")
        }
        #expect(try h.file(GISTStore(url: gist)).booklets.isEmpty)
        // 정리를 옮겨도 그 노트의 영어 제목이 없으면 만들지 않고, 제목을 넣는 명령을 알린다. 정리가 없는 문제풀이 문제집은 만든다.
        try h.direct(BookletTheorems(course: Harness.graphTheory, note: Self.summary), gist: gist)
        try h.direct(
            ProblemEnglishWrite(
                course: Harness.graphTheory, set: NoteTheorem.setID(note: Self.summary),
                problem: NoteTheorem.problemID(note: Self.summary, name: "Theorem 1 Hall"), name: "Theorem 1 Hall",
                text: Self.theoremEnglish.text), gist: gist)
        let untitled = h.cli(["booklet", "make", "EC4207/기말 01 매칭", "proof", "--dry-run"], gist: gist)
        #expect(untitled.code != 0 && untitled.err.contains("기말 01 매칭") && untitled.err.contains("booklet title"), "\(untitled)")
        #expect(h.cli(["booklet", "make", "EC4207/기말 01 매칭", "solve", "--dry-run"], gist: gist).code == 0)
        #expect(h.cli(["booklet", "title", "EC4207/기말 01 매칭", "Final 01 Matchings"], gist: gist).code == 0)
        #expect(h.cli(["booklet", "make", "EC4207/기말 01 매칭", "proof", "--dry-run"], gist: gist).code == 0)
    }

    @Test func bookletShowListsTheNotesTheoremsAndProblems() throws {
        let gist = try Harness.fixtureCopy()
        try Self.summaryNote(gist, h)
        let shown = h.cli(["booklet", "show", "EC4207/기말 01 매칭", "proof"], gist: gist)
        #expect(shown.code == 0, "\(shown.err)")
        #expect(shown.out.contains("기말 01 매칭 Theorem 1 Hall") && shown.out.contains("Exercise 1 1") && !shown.out.contains("Exercise 1 2"))
        // 아직 영어로 옮기지 않은 정리를 표시한다. 옮긴 글을 넣으면 표시가 사라지고 문제집을 만들 수 있다.
        #expect(shown.out.contains("Theorem 1 Hall 영어 글 없음") && !shown.out.contains("Exercise 1 1 영어 글 없음"))
        // 문제집에 찍는 노트의 영어 제목이 없다고 알린다.
        #expect(shown.out.contains("PDF에 찍는 영어 제목 없음"))
        #expect(!h.cli(["booklet", "show", "EC4207/기말 01 매칭", "proof", "--json"], gist: gist).out.contains("englishTitle"))
        #expect(h.cli(["booklet", "theorems", "EC4207/기말 01 매칭"], gist: gist).code == 0)
        let english = h.cli(
            [
                "problem", "english", "EC4207/기말 01 매칭", "Theorem 1 Hall", "--name", "Theorem 1 Hall's Theorem", "--text",
                try scratch("statement.tex", Self.theoremEnglish.text),
            ], gist: gist)
        #expect(english.code == 0, "\(english.err)")
        #expect(h.cli(["booklet", "title", "EC4207/기말 01 매칭", "Final 01 Matchings"], gist: gist).code == 0)
        let translated = h.cli(["booklet", "show", "EC4207/기말 01 매칭", "proof", "--json"], gist: gist)
        let listed = h.cli(["booklet", "show", "EC4207/기말 01 매칭", "proof"], gist: gist).out
        // 목록의 노트 제목과 정리 이름은 노트에 쓴 그대로이고, 문제집에 찍는 영어 제목은 따로 보인다.
        #expect(!listed.contains("영어 글 없음") && listed.contains("기말 01 매칭 Theorem 1 Hall"))
        #expect(listed.contains("PDF에 찍는 제목: Final 01 Matchings") && !listed.contains("Hall's Theorem"))
        #expect(translated.out.contains("\"needsEnglish\" : false") && !translated.out.contains("\"needsEnglish\" : true"))
        #expect(translated.out.contains("\"englishTitle\" : \"Final 01 Matchings\"") && translated.out.contains("\"note\" : \"기말 01 매칭\""))
        #expect(h.cli(["booklet", "make", "EC4207/기말 01 매칭", "proof"], gist: gist).code == 0)
        let json = h.cli(["booklet", "show", "EC4207/기말 01 매칭", "proof", "--json"], gist: gist)
        #expect(json.out.contains(Booklet.id(note: Self.summary, kind: .proof).uuidString) && json.out.contains("\"graded\" : 0"))
        // 패널과 명령줄의 채점은 노트로 문제집을 가리킨다.
        #expect(
            h.cli(
                ["problem", "solve", "EC4207/Exercise 1", "1", "partial", "--mode", "handwriting", "--booklet", "기말 01 매칭"], gist: gist
            ).code == 0)
        #expect(h.cli(["booklet", "show", "EC4207/기말 01 매칭", "proof", "--json"], gist: gist).out.contains("\"graded\" : 1"))
        // 그 노트의 문제집에 없는 문제의 채점은 문제집으로 세지 못한다.
        #expect(h.cli(["problem", "solve", "EC4207/Exercise 1", "2", "correct", "--booklet", "기말 01 매칭"], gist: gist).code != 0)
    }

    // 문제집은 노트와 종류로 가리킨다. 종류는 과목의 페이지처럼 --section으로 받는다.
    @Test func bookletLinkNamesTheNoteAndTheKind() throws {
        let gist = try Harness.fixtureCopy()
        try Self.summaryNote(gist, h)
        let proof = h.cli(["link", "booklet", "EC4207/기말 01 매칭", "--section", "proof"], gist: gist)
        #expect(proof.out.contains(AppLink.booklet(Self.summary, .proof).string), "\(proof.err)")
        #expect(h.cli(["link", "booklet", "EC4207/기말 01 매칭"], gist: gist).out.contains(AppLink.booklet(Self.summary, .solve).string))
        #expect(h.cli(["link", "booklet", "EC4207/기말 01 매칭", "--section", "read"], gist: gist).code != 0)
    }

    @Test func problemKind() throws {
        try h.expectSame(["problem", "kind", "EC4207/Exercise 1", "3a", "proof"], setup: [Self.addSet]) { gist in
            ProblemKindSet(course: course, set: Self.set, problem: try problemID(gist, "3a"), kind: .proof)
        }
    }
}

private func ymd(_ text: String) -> LocalDate {
    guard let day = LocalDate(text) else { preconditionFailure(text) }
    return day
}

private func uuid(_ text: String) -> UUID {
    guard let id = UUID(uuidString: text) else { preconditionFailure(text) }
    return id
}
