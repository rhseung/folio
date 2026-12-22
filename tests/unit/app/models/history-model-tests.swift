import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Testing

@testable import Folio

@MainActor
struct HistoryModelTests {
    // 앱 밖의 Claude(`folio mcp`, 원격)가 쓴 것과 같게, 앱을 거치지 않고 쓴 뒤 폴더를 다시 읽는다.
    func claude(_ action: some Action, in workspace: Workspace) throws {
        let ctx = ActionContext(gist: try #require(workspace.gist), device: UUID(), now: workspace.now, calendar: workspace.calendar)
        ctx.source = .remote
        try ctx.perform(action)
        workspace.reload()
    }

    @Test func aChangeMadeInTheAppIsListedAndUndone() throws {
        let workspace = try fixtureWorkspace()
        let model = HistoryModel(workspace: workspace)
        #expect(model.days.isEmpty)
        let exam = try #require(workspace.run(ExamAdd(course: graphTheory, title: "쪽지시험"))?.made)
        let row = try #require(model.days.first?.rows.first)
        #expect(row.entry.event.source == .app && row.entry.event.place == Workspace.machine)
        #expect(model.unseen.isEmpty)
        #expect(model.target(row)?.link == AppLink(.exam, exam))

        model.undo(row)
        #expect(workspace.error == nil && model.pending == nil)
        #expect(workspace.course(graphTheory)?.file.exams.contains { $0.id == exam } == false)
        let undone = try #require(model.days.first?.rows.first)
        #expect(undone.undone && model.target(undone) == nil)
    }

    @Test func whatTheAppDoesByItselfIsNotListed() throws {
        let workspace = try fixtureWorkspace()
        workspace.run(ExamAdd(course: graphTheory, title: "쪽지시험"), automatic: true)
        #expect(workspace.history.entries.isEmpty)
    }

    @Test func claudesChangesStayOnTodayUntilSeen() throws {
        let workspace = try fixtureWorkspace()
        let model = HistoryModel(workspace: workspace)
        for title in ["1", "2", "3", "4"] { try claude(ExamAdd(course: graphTheory, title: title), in: workspace) }
        #expect(model.unseen.count == 4 && model.shown(model.unseen).count == HistoryModel.shownToday)
        model.markSeen()
        #expect(model.unseen.isEmpty)
        #expect(model.days.flatMap(\.rows).count == 4)
        workspace.reload()
        #expect(model.unseen.isEmpty)
    }

    @Test func aChangeOverwrittenLaterSaysWhy() throws {
        let workspace = try fixtureWorkspace()
        let model = HistoryModel(workspace: workspace)
        let exam = try #require(workspace.run(ExamAdd(course: graphTheory, title: "쪽지시험"))?.made)
        try claude(ExamSet(course: graphTheory, exam: exam, location: .set("B203")), in: workspace)
        let row = try #require(model.unseen.first)
        workspace.run(ExamSet(course: graphTheory, exam: exam, location: .set("B204")))
        model.check()
        #expect(model.refusal(row)?.contains("장소") == true)
        #expect(model.values(row).map { [$0.after, $0.now] } == [["B203", "B204"]])
    }
}
