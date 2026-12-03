import FolioActions
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

struct NoteActionTests {
    static let graphTheory = ActionTests.graphTheory
    static let note = UUID(uuidString: "6f1d2c4e-8a3b-4f5e-9c1d-2b7a8e0f3d41")!
    let device = UUID()
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let gist: GISTStore

    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
    }

    @discardableResult
    func run(_ action: some Action) throws -> ActionContext {
        let ctx = ActionContext(gist: gist, device: device, now: now)
        try action.run(ctx)
        return ctx
    }

    func file() throws -> CourseFile { try ActionContext(gist: gist, device: device).file(Self.graphTheory) }
    func store() throws -> CourseStore { try ActionContext(gist: gist, device: device).store(Self.graphTheory) }
    func text(_ path: String) throws -> String { try String(contentsOf: try store().fileURL(path), encoding: .utf8) }

    @Test func changesSayWhetherNotesOrCardsWereTouched() throws {
        let id = UUID(), unit = UUID()
        let added = try run(NoteAdd(id: id, course: Self.graphTheory, title: "매칭 정리"))
        #expect(added.changes.filter(\.touchesNotes).count == 2 && !added.changes.contains(where: \.touchesStudy))
        let unitAdded = try run(UnitAdd(id: unit, course: Self.graphTheory, title: "매칭"))
        #expect(!unitAdded.changes.contains { $0.touchesNotes || $0.touchesStudy })
        let linked = try run(NoteLink(course: Self.graphTheory, note: id, kind: .unit, units: [unit]))
        #expect(linked.changes.map(\.touchesNotes) == [true])
        let card = StudyCard(device: device, at: now, unitId: unit, front: "p", back: "a")
        let saved = try run(CardSave(course: Self.graphTheory, cards: [card]))
        #expect(saved.changes.map(\.touchesStudy) == [true] && !saved.changes.contains(where: \.touchesNotes))
        let answered = try run(CardFlip(course: Self.graphTheory, unit: unit, card: card.id, known: false))
        #expect(answered.changes.map(\.touchesStudy) == [true])
    }

    @Test func aTrueFalseCardIsKnownWhenThePickedAnswerIsRight() throws {
        let note = UUID(), unit = UUID()
        try run(UnitAdd(id: unit, course: Self.graphTheory, title: "매칭"))
        try run(NoteAdd(id: note, course: Self.graphTheory, title: "기말 01 매칭", kind: .unit, units: [unit]))
        let claim = StudyCard(
            device: device, at: now, unitId: unit, kind: .trueFalse, front: "극대 매칭은 최대 매칭이다.", back: "$P_4$의 가운데 간선이 반례다.", answer: false)
        let term = StudyCard(device: device, at: now, unitId: unit, front: "완전 매칭", back: "모든 꼭짓점을 덮는 매칭")
        try run(CardSave(course: Self.graphTheory, cards: [claim, term], note: note))
        #expect(try store().loadCards(unit: unit).model.cards.map(\.noteId) == [note, note])

        try run(CardFlip(course: Self.graphTheory, unit: unit, card: claim.id, answer: true))
        try run(CardFlip(course: Self.graphTheory, unit: unit, card: claim.id, answer: false))
        try run(CardFlip(course: Self.graphTheory, unit: unit, card: term.id, known: false))
        let flips = try store().log.readAll().studyLog.flips.sorted { $0.at < $1.at }.map(\.event)
        #expect(flips.filter { $0.cardId == claim.id }.map(\.known).sorted { !$0 && $1 } == [false, true])
        #expect(Set(flips.filter { $0.cardId == claim.id }.map(\.answer)) == [true, false])
        let missed = try #require(flips.first { $0.cardId == term.id })
        #expect(!missed.known && missed.answer == nil)

        // 형식과 맞지 않는 넘기기와 없는 노트는 아무것도 쓰지 않고 멈춘다.
        #expect(throws: ActionError.self) { try run(CardFlip(course: Self.graphTheory, unit: unit, card: claim.id)) }
        #expect(throws: ActionError.self) { try run(CardFlip(course: Self.graphTheory, unit: unit, card: term.id, answer: true)) }
        #expect(throws: ActionError.self) { try run(CardSave(course: Self.graphTheory, cards: [term], note: UUID())) }
        var broken = claim
        broken.answer = nil
        #expect(throws: ActionError.self) { try run(CardSave(course: Self.graphTheory, cards: [broken])) }
        #expect(try store().log.readAll().studyLog.flips.count == 3)
    }

    // 객관식 카드는 고른 보기의 번호(1부터)를 받고, 로그에는 맞혔는지와 고른 보기의 차례(0부터)를 남긴다.
    @Test func aChoiceCardRecordsThePickedOption() throws {
        let unit = UUID()
        try run(UnitAdd(id: unit, course: Self.graphTheory, title: "매칭"))
        let card = StudyCard(
            device: device, at: now, unitId: unit, kind: .choice, front: "이분 그래프에 완전 매칭이 있을 조건은?",
            back: "Hall의 정리다.", options: ["Hall의 조건", "Tutte의 조건", "König의 조건"], correct: 0)
        try run(CardSave(course: Self.graphTheory, cards: [card]))
        #expect(try store().loadCards(unit: unit).model.cards.first?.options?.count == 3)

        try run(CardFlip(course: Self.graphTheory, unit: unit, card: card.id, pick: 2))
        try run(CardUnflip(course: Self.graphTheory, unit: unit, card: card.id))
        try run(CardFlip(course: Self.graphTheory, unit: unit, card: card.id, pick: 1))
        let flips = try store().log.readAll().studyLog.flips.sorted { $0.at < $1.at }.map(\.event)
        #expect(flips.map(\.known) == [false, true] && flips.map(\.pick) == [1, 0] && flips.allSatisfy { $0.answer == nil })
        #expect(try study().cards[card.id]?.flips.map(\.pick) == [0])

        // 번호가 없거나 보기 밖이거나 다른 형식의 답이면 아무것도 쓰지 않고 멈춘다.
        for flip in [
            CardFlip(course: Self.graphTheory, unit: unit, card: card.id),
            CardFlip(course: Self.graphTheory, unit: unit, card: card.id, pick: 0),
            CardFlip(course: Self.graphTheory, unit: unit, card: card.id, pick: 4),
            CardFlip(course: Self.graphTheory, unit: unit, card: card.id, answer: true),
        ] {
            #expect(throws: ActionError.self) { try run(flip) }
        }
        #expect(try store().log.readAll().studyLog.flips.count == 2)
    }

    // 무르기는 넘긴 줄을 지우지 않고 그 줄을 가리키는 줄을 더한다.
    @Test func aMistakenAnswerIsTakenBackByAddingALine() throws {
        let unit = UUID()
        try run(UnitAdd(id: unit, course: Self.graphTheory, title: "매칭"))
        let card = StudyCard(device: device, at: now, unitId: unit, front: "완전 매칭", back: "모든 꼭짓점을 덮는 매칭")
        try run(CardSave(course: Self.graphTheory, cards: [card]))
        let undo = CardUnflip(course: Self.graphTheory, unit: unit, card: card.id)
        // 넘긴 적이 없는 카드에는 무를 답이 없다.
        #expect(throws: ActionError.self) { try run(undo) }

        try run(CardFlip(course: Self.graphTheory, unit: unit, card: card.id, known: false))
        #expect(try study().cards[card.id]?.status.isOpen == true)
        #expect(try run(undo).changes.map(\.touchesStudy) == [true])
        let log = try store().log.readAll().studyLog
        let flipped = try #require(log.flips.first?.event.id)
        #expect(log.flips.count == 1 && log.unflips.map(\.event) == [CardUnflipEvent(cardId: card.id, flipId: flipped)])
        #expect(try study().cards[card.id]?.status == .untried)

        // 방금 무른 답은 다시 무르지 못하고, 다시 답한 것은 무를 수 있다. 같은 순간에 쓴 줄도 쓴 차례를 지킨다.
        #expect(throws: ActionError.self) { try run(undo) }
        try run(CardFlip(course: Self.graphTheory, unit: unit, card: card.id))
        #expect(try study().cards[card.id]?.status == .neverWrong)
        try run(undo)
        let after = try store().log.readAll().studyLog
        #expect(after.flips.count == 2 && after.unflips.count == 2)
        #expect(try study().cards[card.id]?.flips.isEmpty == true)

        // 하루 경계(새벽 4시)를 넘기면 어제의 답은 무르지 못한다.
        try run(CardFlip(course: Self.graphTheory, unit: unit, card: card.id, known: false))
        let nextDay = ActionContext(gist: gist, device: device, now: now.addingTimeInterval(24 * 3600))
        #expect(throws: ActionError.self) { try undo.run(nextDay) }
    }

    func study() throws -> CourseStudy {
        let log = try store().log.readAll().studyLog
        let cards = try file().units.flatMap { try store().loadCards(unit: $0.id).model.cards }
        return CourseStudy(file: try file(), cards: cards, log: log, settings: Settings(), calendar: .current, now: now)
    }

    @Test func aTexNoteIsAFileWithAnEntry() throws {
        let id = UUID()
        try run(NoteAdd(id: id, course: Self.graphTheory, title: "매칭 정리", kind: .unit, format: .tex))
        let entry = try #require(try file().notes.first { $0.id == id })
        #expect(entry.path == "Notes/매칭 정리.tex" && entry.kind == .unit)
        let tex = try text(entry.path)
        #expect(tex.hasPrefix("\\documentclass") && tex.contains("\\section*{매칭 정리}") && !tex.contains("---"))
        #expect(try store().note(id: id)?.format == .tex)
    }

    @Test func aReviewNoteMadeForASessionIsItsUnfinishedReviewNote() throws {
        let session = UUID(), id = UUID()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try run(NoteAdd(id: id, course: Self.graphTheory, title: "복습", kind: .review, format: .tex, session: session, exam: UUID()))
        let s = try #require(try file().sessions.first { $0.id == session })
        #expect(s.reviewNoteId == id && s.reviewNoteUnfinished)
        let entry = try #require(try file().notes.first { $0.id == id })
        let linked = try file()
        #expect(linked.meta(of: entry).sessionId == session && entry.examId == nil)
    }

    @Test func aSessionsReviewNoteIsNotTaken() throws {
        let session = UUID(), first = UUID(), second = UUID()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try run(NoteAdd(id: first, course: Self.graphTheory, title: "복습", kind: .review, session: session))
        let name = try file().title(of: try #require(try file().sessions.first { $0.id == session }), calendar: .current)
        #expect(throws: ActionError.rule("회차 \(name)에는 이미 복습 노트가 있습니다")) {
            try run(NoteAdd(id: second, course: Self.graphTheory, title: "복습 2", kind: .review, session: session))
        }
        try run(NoteAdd(id: second, course: Self.graphTheory, title: "복습 2"))
        #expect(throws: ActionError.self) { try run(NoteLink(course: Self.graphTheory, note: second, kind: .review, session: session)) }
        #expect(try file().sessions.first { $0.id == session }?.reviewNoteId == first)
    }

    @Test func relinkingAReviewNoteKeepsItUnfinished() throws {
        let session = UUID(), id = UUID()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try run(NoteAdd(id: id, course: Self.graphTheory, title: "복습", kind: .review, session: session))
        try run(NoteLink(course: Self.graphTheory, note: id, kind: .review, session: session, math: .asciimath))
        let s = try #require(try file().sessions.first { $0.id == session })
        #expect(s.reviewNoteId == id && s.reviewNoteUnfinished)
        #expect(try file().notes.first { $0.id == id }?.math == .asciimath)
    }

    @Test func aReviewNoteGathersSeveralSessions() throws {
        let days = [0.0, 2, 7].map { now.addingTimeInterval($0 * 86_400) }
        let ids = days.map { _ in UUID() }
        for (id, day) in zip(ids, days) { try run(SessionAdd(id: id, course: Self.graphTheory, date: day)) }
        let note = UUID()
        try run(NoteAdd(id: note, course: Self.graphTheory, title: "rdt 정리", kind: .review, session: ids[0]))
        try run(NoteLinkSessions(course: Self.graphTheory, note: note, sessions: [ids[2], ids[1]]))
        #expect(try file().sessions(pointingAt: note).map(\.id) == ids)

        #expect(try file().sessions.filter { ids.contains($0.id) }.allSatisfy(\.reviewNoteUnfinished))
        try run(SessionSet(course: Self.graphTheory, session: ids[1], reviewUnfinished: .set(false)))
        #expect(try !file().sessions.contains { ids.contains($0.id) && $0.reviewNoteUnfinished })

        try run(NoteUnlinkSession(course: Self.graphTheory, note: note, session: ids[0]))
        #expect(try file().sessions(pointingAt: note).map(\.id) == [ids[1], ids[2]])

        #expect(throws: ActionError.self) { try run(NoteUnlinkSession(course: Self.graphTheory, note: note, session: ids[0])) }
        try run(NoteLink(course: Self.graphTheory, note: note, kind: .review, session: ids[0]))
        #expect(try meta(note).sessionIds == ids)
        try run(NoteRemove(course: Self.graphTheory, note: "Notes/rdt 정리.md"))
        #expect(try file().sessions.allSatisfy { $0.reviewNoteId != note })
    }

    @Test func linkingSessionsRefusesBeforeWriting() throws {
        let free = UUID(), taken = UUID(), note = UUID(), other = UUID()
        try run(SessionAdd(id: free, course: Self.graphTheory, date: now))
        try run(SessionAdd(id: taken, course: Self.graphTheory, date: now.addingTimeInterval(86_400)))
        try run(NoteAdd(id: other, course: Self.graphTheory, title: "다른 정리", kind: .review, session: taken))
        try run(NoteAdd(id: note, course: Self.graphTheory, title: "정리", kind: .review))
        #expect(throws: ActionError.self) { try run(NoteLinkSessions(course: Self.graphTheory, note: note, sessions: [free, taken])) }
        #expect(try file().sessions(pointingAt: note).isEmpty)

        #expect(throws: ActionError.self) { try run(NoteLinkSessions(course: Self.graphTheory, note: Self.note, sessions: [free])) }
    }

    @Test func aSecondNoteOfTheSameTitleGetsANumber() throws {
        try run(NoteAdd(id: UUID(), course: Self.graphTheory, title: "09-08(화) 매칭"))
        #expect(try file().notes.map(\.path).contains("Notes/09-08(화) 매칭 2.md"))
    }

    @Test func linkingChangesTheEntryAndLeavesTheFile() throws {
        let before = try text("Notes/09-08(화) 매칭.md")
        try run(NoteLink(course: Self.graphTheory, note: Self.note, kind: .unit))
        #expect(try file().notes.first { $0.id == Self.note }?.kind == .unit)
        #expect(try text("Notes/09-08(화) 매칭.md") == before)
    }

    @Test func removingANoteDropsItsEntry() throws {
        try run(NoteRemove(course: Self.graphTheory, note: "Notes/09-08(화) 매칭.md"))
        #expect(try file().notes.contains { $0.id == Self.note } == false)
    }

    @Test func aTexNotesPDFGoesToExports() throws {
        try run(NoteAdd(id: UUID(), course: Self.graphTheory, title: "증명", format: .tex))
        let folder = TexEngine.outputFolder(for: try store().fileURL("Notes/증명.tex"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let built = folder.appending(path: "\(UUID().uuidString).pdf")
        try Data("%PDF".utf8).write(to: built)
        let elsewhere = FileManager.default.temporaryDirectory.appending(path: "folio-\(UUID().uuidString).pdf")
        try Data("%PDF".utf8).write(to: elsewhere)
        #expect(throws: ActionError.self) { try run(NoteBuild(course: Self.graphTheory, note: "Notes/증명.tex", pdf: elsewhere.path)) }
        let ctx = try run(NoteBuild(course: Self.graphTheory, note: "Notes/증명.tex", pdf: built.path))
        #expect(ctx.changes.first == Change(.added, "2026-3/EC4207 그래프 이론/Study/증명.pdf"))
        #expect(try text("Study/증명.pdf") == "%PDF")
        #expect(throws: ActionError.self) { try run(NoteBuild(course: Self.graphTheory, note: "Notes/09-08(화) 매칭.md", pdf: built.path)) }
    }

    @Test func aNoteBuildReplacesOnlyItsOwnPDF() throws {
        try run(NoteAdd(id: UUID(), course: Self.graphTheory, title: "증명", format: .tex))
        let folder = TexEngine.outputFolder(for: try store().fileURL("Notes/증명.tex"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func built(_ text: String) throws -> String {
            let url = folder.appending(path: "\(UUID().uuidString).pdf")
            try Data(text.utf8).write(to: url)
            return url.path
        }
        let exports = try store().fileURL("Study")
        try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
        try Data("%PDF theirs".utf8).write(to: exports.appending(path: "증명.pdf"))

        #expect(throws: ActionError.conflict("같은 이름의 PDF가 이미 있고 Folio가 만든 것이 아니라서 바꾸지 않았습니다: Study/증명.pdf. 바꾸려면 --overwrite를 줍니다")) {
            try run(NoteBuild(course: Self.graphTheory, note: "Notes/증명.tex", pdf: try built("%PDF mine")))
        }
        #expect(try text("Study/증명.pdf") == "%PDF theirs")
        try run(NoteBuild(course: Self.graphTheory, note: "Notes/증명.tex", pdf: try built("%PDF mine"), overwrite: true))
        #expect(try text("Study/증명.pdf") == "%PDF mine")
        try run(NoteBuild(course: Self.graphTheory, note: "Notes/증명.tex", pdf: try built("%PDF again")))
        #expect(try text("Study/증명.pdf") == "%PDF again")
    }

    @Test func aNoteWithoutAnEntryIsNotBuilt() throws {
        try "\\documentclass{article}\n".write(to: try store().url.appending(path: "Notes/바깥.tex"), atomically: true, encoding: .utf8)
        #expect(throws: ActionError.rule("course.json에 항목이 없는 노트라서 빌드하지 않습니다: Notes/바깥.tex. 먼저 folio note adopt로 들입니다")) {
            try run(NoteBuild(course: Self.graphTheory, note: "Notes/바깥.tex"))
        }
    }

    @Test func anExamSummarysPDFGoesToStudy() throws {
        try run(NoteAdd(id: UUID(), course: Self.graphTheory, title: "중간 정리", kind: .examSummary, format: .tex))
        let folder = TexEngine.outputFolder(for: try store().fileURL("Notes/중간 정리.tex"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let built = folder.appending(path: "\(UUID().uuidString).pdf")
        try Data("%PDF".utf8).write(to: built)
        try run(NoteBuild(course: Self.graphTheory, note: "Notes/중간 정리.tex", pdf: built.path))
        #expect(try text("Study/중간 정리.pdf") == "%PDF")
        #expect(try file().materials.contains { $0.path == "Study/중간 정리.pdf" })
    }

    @Test func migrationMovesFolioKeysOnly() throws {
        let gone = UUID()
        let notes = try store().url.appending(path: "Notes")
        try "---\nid: \(Self.note.uuidString)\nkind: review\nsessionId: \(gone.uuidString)\nauthor: 나\n---\n\n# 사본\n"
            .write(to: notes.appending(path: "사본.md"), atomically: true, encoding: .utf8)
        try run(NoteMigrate(course: Self.graphTheory))

        let entry = try #require(try file().notes.first { $0.path == "Notes/사본.md" })
        let migrated = try file()
        #expect(entry.id != Self.note && entry.kind == .review && migrated.meta(of: entry).sessionId == nil)
        #expect(try text("Notes/사본.md") == "---\nauthor: 나\n---\n\n# 사본\n")

        let after = try file()
        try run(NoteMigrate(course: Self.graphTheory))
        #expect(try file().notes == after.notes)
    }

    func entryWithFrontmatter(_ frontmatter: String, body: String, tags: [String] = [], exam: UUID? = nil) throws -> UUID {
        let id = UUID()
        try run(NoteAdd(id: id, course: Self.graphTheory, title: "기출", kind: .examSummary, exam: exam))
        try ActionContext(gist: gist, device: device, now: now).edit(Self.graphTheory) { f in
            f.notes[try #require(f.notes.firstIndex { $0.id == id })].tags = tags
        }
        try "---\n\(frontmatter)---\n\(body)".write(to: try store().fileURL("Notes/기출.md"), atomically: true, encoding: .utf8)
        return id
    }

    func entry(_ id: UUID) throws -> NoteEntry { try #require(try file().notes.first { $0.id == id }) }

    @Test func migrationMergesTagsIntoAnExistingEntry() throws {
        let id = try entryWithFrontmatter("tags:\n  - math/graph-theory\n  - type/exam\ndate: 2026-09-21\n", body: "\n# 기출\n")
        let preview = ActionContext(gist: gist, device: device, now: now, dryRun: true)
        try NoteMigrate(course: Self.graphTheory).run(preview)
        let field = preview.changes.compactMap { $0.fields?.first { $0.name == "tags" } }.first
        let tags = try #require(field)
        #expect(tags.before == .array([]) && tags.after == .array([.string("math/graph-theory"), .string("type/exam")]))
        #expect(try entry(id).tags == [] && text("Notes/기출.md").hasPrefix("---\ntags:"))

        try run(NoteMigrate(course: Self.graphTheory))
        #expect(try entry(id).tags == ["math/graph-theory", "type/exam"])
        #expect(try text("Notes/기출.md") == "---\ndate: 2026-09-21\n---\n\n# 기출\n")
        let after = try file()
        try run(NoteMigrate(course: Self.graphTheory))
        #expect(try file().notes == after.notes)
    }

    @Test func migrationKeepsTheEntrysValues() throws {
        let exam = UUID(), other = UUID()
        try run(ExamAdd(id: exam, course: Self.graphTheory, title: "모의고사"))
        try run(ExamAdd(id: other, course: Self.graphTheory, title: "기말"))
        let id = try entryWithFrontmatter(
            "kind: review\nexamId: \(other)\ntags: [type/exam, math/graph]\nmath: latex\n",
            body: "\n# 기출\n", tags: ["mine", "type/exam"], exam: exam)
        let before = try entry(id)
        try run(NoteMigrate(course: Self.graphTheory))
        let merged = try entry(id)
        #expect(merged.tags == ["mine", "type/exam", "math/graph"])
        #expect(merged.kind == .examSummary && merged.examId == exam && merged.math == before.math && before.math == .asciimath)
    }

    @Test func migrationFillsAnEmptyExam() throws {
        let exam = UUID()
        try run(ExamAdd(id: exam, course: Self.graphTheory, title: "모의고사"))
        let id = try entryWithFrontmatter("examId: \(exam)\n", body: "\n# 기출\n")
        try run(NoteMigrate(course: Self.graphTheory))
        #expect(try entry(id).examId == exam)
    }

    @Test func migrationKeepsTheEntrysID() throws {
        let old = UUID()
        let id = try entryWithFrontmatter("id: \(old)\ntags: [a]\n", body: "\n# 기출\n")
        let quiet = ActionContext(gist: gist, device: device, now: now, dryRun: true)
        try NoteMigrate(course: Self.graphTheory).run(quiet)
        #expect(quiet.notes.isEmpty)

        try run(NoteAdd(id: UUID(), course: Self.graphTheory, title: "모음", body: "[[note:\(old.uuidString.lowercased())|기출]]\n"))
        let preview = ActionContext(gist: gist, device: device, now: now, dryRun: true)
        try NoteMigrate(course: Self.graphTheory).run(preview)
        #expect(
            preview.notes == [
                "Notes/기출.md: frontmatter의 id \(old.uuidString) 대신 course.json 항목의 ID를 둡니다. 옛 ID를 가리키는 곳 1개(회차, 노트)는 손으로 고칩니다"
            ])

        try run(NoteMigrate(course: Self.graphTheory))
        #expect(try entry(id).id == id && !file().notes.contains { $0.id == old })
        #expect(try text("Notes/기출.md") == "\n# 기출\n")
    }

    @Test func migrationLeavesTheBodyAsItIs() throws {
        let body = "\n# 기출\n\n- [ ] 문제 $x^2$ ^q1\n\n```\n---\nid: not frontmatter\n```\n\n끝  \n\n"
        _ = try entryWithFrontmatter("tags: [a]\nscope: \"HW1, 기초\"\ndate: 2026-09-21\n", body: body)
        try run(NoteMigrate(course: Self.graphTheory))
        #expect(try text("Notes/기출.md") == "---\nscope: \"HW1, 기초\"\ndate: 2026-09-21\n---\n" + body)
    }

    @Test func migrationKeepsOneReviewNotePerSession() throws {
        let session = UUID()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        let notes = try store().url.appending(path: "Notes")
        for name in ["정리", "정리 2"] {
            try "---\nid: \(UUID().uuidString)\nkind: review\nsessionId: \(session.uuidString)\n---\n\n# \(name)\n"
                .write(to: notes.appending(path: "\(name).md"), atomically: true, encoding: .utf8)
        }
        try run(NoteMigrate(course: Self.graphTheory))
        let claims = try file().notes.filter { $0.path.hasPrefix("Notes/정리") }

        let pointed = try #require(try file().sessions.first { $0.id == session }?.reviewNoteId)
        #expect(claims.count == 2 && claims.contains { $0.id == pointed })
    }

    func meta(_ id: UUID) throws -> NoteMeta {
        let f = try file()
        return f.meta(of: try #require(f.notes.first { $0.id == id }))
    }

    func oldName() throws {
        try run(NoteMove(course: Self.graphTheory, note: "Notes/09-08(화) 매칭.md", to: "2주차-1"))
    }

    @Test func retitlingRenamesOldSessionNotesAndUndoTurnsThemBack() throws {
        let session = UUID(), review = UUID(), mine = UUID(), own = UUID()
        try oldName()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try linkUnit("Matchings", to: session)
        try run(NoteLink(course: Self.graphTheory, note: Self.note, kind: .rough, session: session))
        try run(NoteAdd(id: review, course: Self.graphTheory, title: "9주차-1 정리", kind: .review, session: session))
        try run(NoteAdd(id: mine, course: Self.graphTheory, title: "모음", body: "[[2주차-1]]와 [[9주차-1 정리#예시|예시]], [[다른 노트]]\n"))
        let other = UUID()
        try run(SessionAdd(id: other, course: Self.graphTheory, date: now.addingTimeInterval(86400)))
        try run(NoteAdd(id: own, course: Self.graphTheory, title: "내 필기", kind: .rough, session: other))

        let gone = UUID(), third = UUID()
        try run(SessionAdd(id: third, course: Self.graphTheory, date: now.addingTimeInterval(2 * 86400)))
        try run(NoteAdd(id: gone, course: Self.graphTheory, title: "9주차-3", kind: .rough, session: third))
        try FileManager.default.removeItem(at: try store().fileURL("Notes/9주차-3.md"))
        let before = try ["Notes/2주차-1.md", "Notes/9주차-1 정리.md", "Notes/모음.md"].map(text)

        let s = try #require(try file().sessions.first { $0.id == session })
        let rough = try file().noteTitle(for: s, kind: .rough, calendar: .current)
        #expect(try rough == file().recordingName(of: s, calendar: .current))
        let dry = ActionContext(gist: gist, device: device, now: now, dryRun: true)
        try NoteRetitleSessions(course: Self.graphTheory).run(dry)
        #expect(
            dry.changes.filter { $0.kind == .moved }.count == 2
                && dry.changes.contains { $0.kind == .changed && $0.path.hasSuffix("모음.md") })
        #expect(try text("Notes/2주차-1.md") == before[0])

        let batch = try #require(try run(NoteRetitleSessions(course: Self.graphTheory)).made)
        let paths = try Dictionary(uniqueKeysWithValues: file().notes.map { ($0.id, $0.path) })
        #expect(paths[Self.note] == "Notes/\(rough).md" && paths[review] == "Notes/\(rough) 정리.md")
        #expect(paths[own] == "Notes/내 필기.md" && paths[gone] == "Notes/9주차-3.md")
        #expect(try text("Notes/\(rough).md").hasPrefix("# \(rough)\n"))
        #expect(try text("Notes/\(rough) 정리.md").hasPrefix("# \(rough) 정리\n"))
        #expect(try text("Notes/모음.md") == "[[\(rough)]]와 [[\(rough) 정리#예시|예시]], [[다른 노트]]\n")
        #expect(try run(NoteRetitleSessions(course: Self.graphTheory)).made == nil)

        try run(CleanupUndo(batch: batch))
        let undone = try Dictionary(uniqueKeysWithValues: file().notes.map { ($0.id, $0.path) })
        #expect(undone[Self.note] == "Notes/2주차-1.md" && undone[review] == "Notes/9주차-1 정리.md")
        #expect(try ["Notes/2주차-1.md", "Notes/9주차-1 정리.md", "Notes/모음.md"].map(text) == before)
    }

    @Test func retitlingFollowsTheNamesOfLinksByID() throws {
        let session = UUID(), mine = UUID(), elsewhere = UUID()
        try oldName()
        let robotics = UUID(uuidString: "C0000000-0000-4000-8000-000000000003")!
        let id = Self.note.uuidString
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try linkUnit("Matchings", to: session)
        try run(NoteLink(course: Self.graphTheory, note: Self.note, kind: .rough, session: session))
        let body = "[[note:\(id)|2주차-1]], [[note:\(id)#^c1|2주차-1]], [[note:\(id)|첫 수업]], [[note:\(id)]]\n"
        try run(NoteAdd(id: mine, course: Self.graphTheory, title: "모음", body: body))
        try run(NoteAdd(id: elsewhere, course: robotics, title: "참고", body: "![[note:\(id)#정의|2주차-1]]\n"))
        let roboticsStore = try ActionContext(gist: gist, device: device).store(robotics)
        let other = { try String(contentsOf: roboticsStore.fileURL("Notes/참고.md"), encoding: .utf8) }

        let batch = try #require(try run(NoteRetitleSessions(course: Self.graphTheory)).made)
        let rough = try #require(try file().notes.first { $0.id == Self.note }).path.dropFirst("Notes/".count).dropLast(".md".count)
        #expect(try text("Notes/모음.md") == "[[note:\(id)|\(rough)]], [[note:\(id)#^c1|\(rough)]], [[note:\(id)|첫 수업]], [[note:\(id)]]\n")
        #expect(try other() == "![[note:\(id)#정의|\(rough)]]\n")

        try run(CleanupUndo(batch: batch))
        #expect(try text("Notes/모음.md") == body)
        #expect(try other() == "![[note:\(id)#정의|2주차-1]]\n")
    }

    @Test func renamingANoteFollowsItsLinksAndUndoTurnsThemBack() throws {
        let id = Self.note.uuidString, mine = UUID()
        let body = "[[09-08(화) 매칭#Matching]], [[note:\(id)|09-08(화) 매칭]], [[note:\(id)|첫 수업]]\n"
        try run(NoteAdd(id: mine, course: Self.graphTheory, title: "모음", body: body))
        let before = try text("Notes/09-08(화) 매칭.md")

        let dry = ActionContext(gist: gist, device: device, now: now, dryRun: true)
        try NoteMove(course: Self.graphTheory, note: "Notes/09-08(화) 매칭.md", to: "매칭 기초").run(dry)
        #expect(
            dry.changes.contains(Change(.moved, "2026-3/EC4207 그래프 이론/Notes/09-08(화) 매칭.md", to: "2026-3/EC4207 그래프 이론/Notes/매칭 기초.md")))
        #expect(try text("Notes/09-08(화) 매칭.md") == before && dry.made == nil)

        let ran = try run(NoteMove(course: Self.graphTheory, note: "Notes/09-08(화) 매칭.md", to: "매칭 기초.md"))
        let batch = try #require(ran.made)
        #expect(ran.changes.contains { $0.touchesNotes })
        #expect(try file().notes.first { $0.id == Self.note }?.path == "Notes/매칭 기초.md")
        #expect(try text("Notes/매칭 기초.md").hasPrefix("# 매칭 기초\n"))
        #expect(try text("Notes/모음.md") == "[[매칭 기초#Matching]], [[note:\(id)|매칭 기초]], [[note:\(id)|첫 수업]]\n")
        #expect(try store().note(at: "Notes/09-08(화) 매칭.md") == nil)

        try run(CleanupUndo(batch: batch))
        #expect(try file().notes.first { $0.id == Self.note }?.path == "Notes/09-08(화) 매칭.md")
        #expect(try text("Notes/09-08(화) 매칭.md") == before && text("Notes/모음.md") == body)
    }

    @Test func movingANoteIntoAFolderKeepsItsPicturesAndAvoidsTakenNames() throws {
        let picture = UUID(), other = UUID()
        try run(NoteAdd(id: picture, course: Self.graphTheory, title: "그림 노트", body: "# 그림 노트\n\n![](assets/a.png)\n"))
        try run(NoteAdd(id: other, course: Self.graphTheory, title: "다른 노트"))
        try run(NoteMove(course: Self.graphTheory, note: "Notes/다른 노트.md", to: "정리/다른 노트"))
        #expect(try store().noteFolders() == ["", "정리"])

        let batch = try #require(try run(NoteMove(course: Self.graphTheory, note: "Notes/그림 노트.md", to: "정리/다른 노트")).made)
        #expect(try file().notes.first { $0.id == picture }?.path == "Notes/정리/다른 노트 2.md")
        #expect(try text("Notes/정리/다른 노트 2.md") == "# 다른 노트 2\n\n![](../assets/a.png)\n")

        try run(CleanupUndo(batch: batch))
        #expect(try text("Notes/그림 노트.md") == "# 그림 노트\n\n![](assets/a.png)\n")

        try run(NoteMove(course: Self.graphTheory, note: "Notes/그림 노트.md", to: "그림 노트"))
        #expect(try file().notes.first { $0.id == picture }?.path == "Notes/그림 노트.md")
    }

    @Test func aNoteWithoutAnEntryMovesWithItsLinks() throws {
        let notes = try store().url.appending(path: "Notes")
        try "# 그림\n\n![](assets/a.png)\n".write(to: notes.appending(path: "그림.md"), atomically: true, encoding: .utf8)
        try run(NoteAdd(id: UUID(), course: Self.graphTheory, title: "모음", body: "[[그림]]\n"))
        let entries = try file().notes
        let batch = try #require(try run(NoteMove(course: Self.graphTheory, note: "Notes/그림.md", to: "정리/도식")).made)
        #expect(try text("Notes/정리/도식.md") == "# 도식\n\n![](../assets/a.png)\n")
        #expect(try text("Notes/모음.md") == "[[도식]]\n")
        #expect(try file().notes == entries)
        try run(CleanupUndo(batch: batch))
        #expect(try text("Notes/그림.md") == "# 그림\n\n![](assets/a.png)\n" && text("Notes/모음.md") == "[[그림]]\n")
    }

    func build(_ path: String, _ text: String) throws {
        let folder = TexEngine.outputFolder(for: try store().fileURL(path))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(UUID().uuidString).pdf")
        try Data(text.utf8).write(to: url)
        try run(NoteBuild(course: Self.graphTheory, note: path, pdf: url.path))
    }

    @Test func renamingATexNoteTakesItsBuiltPDFAlong() throws {
        let id = UUID()
        try run(NoteAdd(id: id, course: Self.graphTheory, title: "증명", format: .tex))
        try build("Notes/증명.tex", "%PDF mine")
        let material = try #require(try file().materials.first { $0.path == "Study/증명.pdf" }?.id)

        let dry = ActionContext(gist: gist, device: device, now: now, dryRun: true)
        try NoteMove(course: Self.graphTheory, note: "Notes/증명.tex", to: "정리/귀류법").run(dry)
        #expect(dry.changes.contains(Change(.moved, "2026-3/EC4207 그래프 이론/Study/증명.pdf", to: "2026-3/EC4207 그래프 이론/Study/귀류법.pdf")))
        #expect(try text("Study/증명.pdf") == "%PDF mine")

        let batch = try #require(try run(NoteMove(course: Self.graphTheory, note: "Notes/증명.tex", to: "정리/귀류법")).made)
        #expect(try file().notes.first { $0.id == id }?.path == "Notes/정리/귀류법.tex")
        #expect(try text("Notes/정리/귀류법.tex").contains("\\section*{귀류법}"))
        #expect(
            try text("Study/귀류법.pdf") == "%PDF mine" && !FileManager.default.fileExists(atPath: try store().fileURL("Study/증명.pdf").path))
        #expect(try file().materials.first { $0.id == material }?.path == "Study/귀류법.pdf")
        try build("Notes/정리/귀류법.tex", "%PDF again")
        #expect(try text("Study/귀류법.pdf") == "%PDF again")

        try run(CleanupUndo(batch: batch, course: Self.graphTheory))
        #expect(try file().notes.first { $0.id == id }?.path == "Notes/증명.tex")
        #expect(try text("Study/증명.pdf") == "%PDF again")
        #expect(try file().materials.first { $0.id == material }?.path == "Study/증명.pdf")
    }

    @Test func aPDFNotBuiltHereOrWithNowhereToGoStays() throws {
        try run(NoteAdd(id: UUID(), course: Self.graphTheory, title: "증명", format: .tex))
        let study = try store().fileURL("Study")
        try FileManager.default.createDirectory(at: study, withIntermediateDirectories: true)
        try Data("%PDF theirs".utf8).write(to: study.appending(path: "증명.pdf"))
        let note = try #require(try store().note(at: "Notes/증명.tex"))
        #expect(try store().builtPDF(of: note, in: file()) == nil)
        try run(NoteMove(course: Self.graphTheory, note: "Notes/증명.tex", to: "귀류법"))
        #expect(try text("Study/증명.pdf") == "%PDF theirs" && !FileManager.default.fileExists(atPath: study.appending(path: "귀류법.pdf").path))

        try build("Notes/귀류법.tex", "%PDF mine")
        try Data("%PDF other".utf8).write(to: study.appending(path: "대우.pdf"))
        let renamed = try #require(try store().note(at: "Notes/귀류법.tex"))
        let pdf = try #require(try store().builtPDFMove(of: renamed, to: store().fileURL("Notes/대우.tex"), in: file()))
        #expect(pdf.from == "Study/귀류법.pdf" && pdf.to == "Study/대우.pdf" && pdf.blocked)
        try run(NoteMove(course: Self.graphTheory, note: "Notes/귀류법.tex", to: "대우"))
        #expect(try text("Notes/대우.tex").contains("\\section*{대우}"))
        #expect(try text("Study/귀류법.pdf") == "%PDF mine" && text("Study/대우.pdf") == "%PDF other")
    }

    @Test func aNoteStaysInNotesAndKeepsItsFormat() throws {
        for to in ["assets/x", "Exports/x", ".hidden/x", "x.tex", "../x", "  "] {
            #expect(throws: ActionError.self, "\(to)") { try run(NoteMove(course: Self.graphTheory, note: "Notes/09-08(화) 매칭.md", to: to)) }
        }
        #expect(try run(NoteMove(course: Self.graphTheory, note: "Notes/09-08(화) 매칭.md", to: "09-08(화) 매칭")).made == nil)
        #expect(try file().notes.first { $0.id == Self.note }?.path == "Notes/09-08(화) 매칭.md")
    }

    @Test func aSessionNotesUnitsFollowTheSession() throws {
        let session = UUID(), unit = UUID(), note = UUID()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try run(UnitAdd(id: unit, course: Self.graphTheory, title: "매칭"))
        try run(UnitLink(course: Self.graphTheory, unit: unit, sessions: [session]))
        try run(SessionNote(id: note, course: Self.graphTheory, session: session, kind: .review))
        #expect(try file().notes.first { $0.id == note }?.unitIds == [])
        #expect(try meta(note).unitIds == [unit] && meta(note).sessionId == session)
        try run(UnitLink(course: Self.graphTheory, unit: unit, sessions: [session], linked: false))
        #expect(try meta(note).unitIds == [])
    }

    @Test func anExamSummarysUnitsFollowTheScope() throws {
        let exam = UUID(), unit = UUID(), note = UUID()
        try run(ExamAdd(id: exam, course: Self.graphTheory, title: "모의고사"))
        try run(UnitAdd(id: unit, course: Self.graphTheory, title: "매칭"))
        try run(ExamSummary(note: note, course: Self.graphTheory, exam: exam))
        #expect(try meta(note).unitIds == [])
        try run(ExamScope(course: Self.graphTheory, exam: exam, unit: unit))
        #expect(try meta(note).unitIds == [unit])
    }

    @Test func changingKindDropsTheOtherKindsLinks() throws {
        let session = UUID(), unit = UUID(), other = UUID(), note = UUID()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try run(UnitAdd(id: unit, course: Self.graphTheory, title: "매칭"))
        try run(UnitAdd(id: other, course: Self.graphTheory, title: "트리"))
        try run(UnitLink(course: Self.graphTheory, unit: unit, sessions: [session]))
        try run(NoteAdd(id: note, course: Self.graphTheory, title: "필기", kind: .rough, session: session))
        try run(NoteLink(course: Self.graphTheory, note: note, kind: .unit, units: [other]))
        #expect(try meta(note).unitIds == [other] && meta(note).sessionId == nil)
        #expect(try file().sessions.first { $0.id == session }?.roughNoteId == nil)
        try run(NoteLink(course: Self.graphTheory, note: note, kind: .rough, session: session, units: [other]))
        #expect(try file().notes.first { $0.id == note }?.unitIds == [])
        #expect(try meta(note).unitIds == [unit])
    }

    @Test func aSessionPointsOnlyAtANoteOfItsSlotsKind() throws {
        let session = UUID(), note = UUID()
        try run(SessionAdd(id: session, course: Self.graphTheory, date: now))
        try run(NoteAdd(id: note, course: Self.graphTheory, title: "메모"))
        let ctx = ActionContext(gist: gist, device: device, now: now)
        #expect(throws: ActionError.self) {
            try ctx.edit(Self.graphTheory) { f in
                if let i = f.sessions.firstIndex(where: { $0.id == session }) { f.sessions[i].reviewNoteId = note }
            }
        }
    }

    func linkUnit(_ title: String, to session: UUID) throws {
        let unit = UUID()
        try run(UnitAdd(id: unit, course: Self.graphTheory, title: title))
        try run(UnitLink(course: Self.graphTheory, unit: unit, sessions: [session]))
    }

    @Test func importCalendarMakesTheNoteAReviewNote() throws {
        let note = UUID()
        try run(NoteAdd(id: note, course: Self.graphTheory, title: "평면 그래프"))
        let start = ISO8601DateFormatter().date(from: "2026-10-26T01:00:00Z")!
        try run(
            ImportCalendar(meetings: [
                CalendarMeeting(course: "EC4207 그래프 이론", start: start, end: start + 4500, room: "A229", topic: "평면 그래프")
            ]))
        let s = try #require(try file().sessions.first { $0.reviewNoteId == note })
        #expect(try meta(note).kind == .review && meta(note).sessionId == s.id)
    }

    @Test func proposalTargetsFollowWhatEachCommandWrites() {
        #expect(
            Actions.targets[NoteWrite.command]
                == ProposalTarget(arguments: ["course", "note"], effect: .replaces(covers: [NoteEdit.command])))
        #expect(Actions.targets[ExamSet.command] == ProposalTarget(arguments: ["course", "exam"], effect: .sets))
        #expect(Actions.targets[NoteLink.command]?.effect == .sets)
        #expect(Actions.targets[MaterialWrite.command]?.effect == .replaces(covers: []))
        for additive in [
            NoteEdit.command, NoteAdd.command, ExamAdd.command, SessionAdd.command, ScoreAdd.command, ProblemSolve.command,
            ExamRemove.command, MaterialTrack.command, UnitLink.command,
        ] {
            #expect(Actions.targets[additive] == nil, "\(additive)")
        }
    }
}
