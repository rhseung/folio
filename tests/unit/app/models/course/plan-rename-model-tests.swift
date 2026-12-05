import FolioActions
import FolioCore
import FolioDomain
import Foundation
import Testing

@testable import Folio

@MainActor
struct PlanRenameModelTests {
    @Test func namingARowWithAnotherOfTheSameDayMakesOneRowWithAStepPerNote() throws {
        let p = try PlanModelTests().planned()
        let model = PlanModel(workspace: p.workspace, scope: .course(graphTheory))
        // 모레의 노트를 오늘로 앞당겨 같은 날의 줄로 만든다.
        model.advance(try #require(model.board.next.last?.rows.first))
        let hall = try #require(model.board.today.first { $0.kind == .note(p.hall) })
        #expect(hall.commands(today: model.today).contains(.rename))

        model.rename(hall)
        let sheet = try #require(model.renaming)
        #expect(sheet.title.isEmpty && sheet.placeholder == hall.title && !sheet.isNamed && !sheet.canSave)
        #expect(sheet.choices.map(\.detail) == ["증가 경로"])
        sheet.toggle(try #require(sheet.choices.first))
        sheet.title = "매칭 몰아서"
        #expect(sheet.canSave && sheet.apply())

        let row = try #require(model.board.today.first { $0.title == "매칭 몰아서" })
        #expect(row.spansNotes && row.topic == "01, 02")
        #expect(row.steps.first.map { model.label($0, in: row) } == "01 정독")
        // 줄의 이름은 노트를 열지 않고, 단계는 제 노트를 연다.
        #expect(model.destination(row, step: nil) == nil)
        let read = row.steps.first { $0.note == p.paths && $0.stage == .read }
        guard case .link(let note, let cards)? = model.destination(row, step: read) else { throw Failure() }
        #expect(note == AppLink(.note, p.paths) && cards == AppLink(.noteCards, p.paths))

        // 이름을 지우면 노트마다의 줄로 돌아간다.
        model.rename(row)
        let again = try #require(model.renaming)
        #expect(again.title == "매칭 몰아서" && again.isNamed && again.unname())
        #expect(!model.board.today.contains { $0.title == "매칭 몰아서" })
    }

    struct Failure: Error {}
}
