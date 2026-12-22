import FolioActions
import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

@Suite("Change history of actions")
struct HistoryUndoTests {
    static let course = UUID(uuid: (0xC0, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 2))
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let gist: GISTStore

    init() throws { gist = GISTStore(url: try Fixture.standard.copyToTemp()) }

    // 실행마다 컨텍스트와 기기를 새로 만들어, 다른 기기가 디스크에서 읽어 되돌리는 것과 같게 한다.
    @discardableResult
    func perform(_ action: some Action, source: HistorySource? = .remote, at date: Date? = nil, dryRun: Bool = false) throws
        -> ActionContext
    {
        let ctx = ActionContext(gist: gist, device: UUID(), now: date ?? now, dryRun: dryRun)
        (ctx.source, ctx.machine) = (source, "iPhone")
        try ctx.perform(action)
        return ctx
    }

    var context: ActionContext { ActionContext(gist: gist, device: UUID(), now: now) }

    func file() throws -> CourseFile { try context.file(Self.course) }

    func history() throws -> [HistoryEntry] { try context.history().entries }

    func component() throws -> UUID {
        try #require(perform(ComponentAdd(course: Self.course, name: "시험", weight: 10), source: nil).made)
    }

    func bare(_ file: CourseFile) throws -> JSONValue? { HistoryDiff.bare(try JSONValue(file)) }

    @Test("an added score is recorded with its words and undone from another device")
    func add() throws {
        let component = try component()
        let before = try bare(file())
        let made = try #require(perform(ScoreAdd(course: Self.course, component: component, title: "중간고사", score: 72, max: 100)).made)
        let entry = try #require(history().first)
        #expect(entry.event.title == "점수 '중간고사'를 추가했습니다")
        #expect(entry.event.source == .remote && entry.event.machine == "iPhone" && entry.event.course == Self.course)
        #expect(try file().scores.contains { $0.id == made })

        try perform(HistoryUndo(change: entry.id), source: .app)
        #expect(try bare(file()) == before)
        #expect(try history().map(\.id) == [entry.id])
        #expect(try history().first?.undoneAt == now)
        #expect(throws: ActionError.self) { try perform(HistoryUndo(change: entry.id)) }
    }

    @Test("a removed exam comes back with everything the removal cleared")
    func remove() throws {
        let exam = try #require(perform(ExamAdd(course: Self.course, title: "쪽지시험"), source: nil).made)
        try perform(ExamSet(course: Self.course, exam: exam, scopeText: .set("1장")), source: nil)
        let before = try bare(file())
        try perform(ExamRemove(course: Self.course, exam: exam))
        let entry = try #require(history().first)
        #expect(entry.event.title.contains("쪽지시험"))
        try perform(HistoryUndo(change: entry.id))
        #expect(try bare(file()) == before)
    }

    @Test("a value changed again stops the undo and writes nothing")
    func conflict() throws {
        let component = try component()
        let score = try #require(
            perform(ScoreAdd(course: Self.course, component: component, title: "HW", score: 7, max: 10), source: nil).made)
        try perform(ScoreSet(course: Self.course, score: score, value: .set(8), max: .set(20)))
        try perform(ScoreSet(course: Self.course, score: score, value: .set(9)), source: .app, at: now.addingTimeInterval(60))
        let claude = try #require(history().last)
        let file = try file()
        let reason = try #require(ReadContext(context).refusals(of: [claude])[claude.id])
        #expect(!reason.contains("9"), "the reason must not tell a grade")
        let error = #expect(throws: ActionError.self) { try perform(HistoryUndo(change: claude.id)) }
        #expect(error == .conflict(reason))
        #expect(try self.file() == file)

        try perform(HistoryUndo(change: history()[0].id))
        #expect(try ReadContext(context).refusals(of: [claude]).isEmpty)
        try perform(HistoryUndo(change: claude.id))
        #expect(try self.file().scores.first { $0.id == score }.map { [$0.score, $0.max] } == [7, 10])
    }

    @Test("undoing one change of two keeps the other")
    func outOfOrder() throws {
        let exam = try #require(perform(ExamAdd(course: Self.course, title: "퀴즈"), source: nil).made)
        try perform(ExamSet(course: Self.course, exam: exam, location: .set("B203")))
        let first = try #require(history().first)
        try perform(ExamSet(course: Self.course, exam: exam, memo: .set("계산기")), at: now.addingTimeInterval(1))
        try perform(HistoryUndo(change: first.id), at: now.addingTimeInterval(2))
        let after = try #require(file().exams.first { $0.id == exam })
        #expect(after.location.isEmpty && after.memo == "계산기")
    }

    @Test("dry runs, unsourced runs and runs that change nothing leave no record")
    func quiet() throws {
        try perform(ExamAdd(course: Self.course, title: "A"), dryRun: true)
        let exam = try #require(perform(ExamAdd(course: Self.course, title: "B"), source: nil).made)
        try perform(ExamSet(course: Self.course, exam: exam, title: .set("B")))
        #expect(try history().isEmpty)
    }

    @Test("a change older than thirty days is not undone")
    func old() throws {
        try perform(ExamAdd(course: Self.course, title: "A"), at: now.addingTimeInterval(-31 * 86_400))
        let line = try #require(gist.log.readAll().first)
        #expect(throws: ActionError.self) { try perform(HistoryUndo(change: line.id)) }
    }

    @Test("a change that also moved files says why it is not undone here")
    func files() throws {
        try perform(NoteAdd(course: Self.course, title: "기록 시험"))
        let entry = try #require(history().first)
        #expect(entry.event.files == true)
        #expect(entry.fixedRefusal != nil)
        #expect(throws: ActionError.self) { try perform(HistoryUndo(change: entry.id)) }
    }

    @Test("settings are recorded and undone")
    func settings() throws {
        var settings = try context.settings()
        let before = settings.dayBoundaryMinutes
        settings.dayBoundaryMinutes = before + 1
        try perform(SettingsSet(settings: settings), source: .app)
        try perform(HistoryUndo(change: #require(history().first).id))
        #expect(try context.settings().dayBoundaryMinutes == before)
    }

    @Test("seeing changes on one device clears them on every device")
    func seen() throws {
        try perform(ExamAdd(course: Self.course, title: "A"))
        let id = try #require(context.history().unseen.first).id
        try perform(HistorySeen(changes: [id]), source: .app)
        #expect(try context.history().unseen.isEmpty)
        #expect(try history().map(\.id) == [id])
        let lines = try gist.log.readAll().count
        try perform(HistorySeen(changes: [id]), source: .app)
        #expect(try gist.log.readAll().count == lines)
    }

    @Test("the detail names each value in the action's order and marks grades")
    func values() throws {
        let component = try component()
        try perform(ScoreAdd(course: Self.course, component: component, title: "중간고사", score: 72, max: 100, mean: 61.5))
        let score = try #require(file().scores.last).id
        let added = try #require(history().first)
        let rows = added.values(ReadContext(context))
        #expect(rows.map(\.label) == ["성적 항목", "제목", "받은 점수", "만점", "평균", "면제"])
        #expect(rows.map(\.after) == ["시험", "중간고사", "72", "100", "61.5", "아니요"])
        #expect(rows.allSatisfy { $0.isGrade && $0.before == nil && $0.now == nil })

        try perform(ScoreSet(course: Self.course, score: score, value: .set(74)), at: now.addingTimeInterval(1))
        #expect(added.values(ReadContext(context)).first { $0.label == "받은 점수" }?.now == "74")
    }
}
