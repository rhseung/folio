import FolioAI
import FolioDomain
import FolioFixtures
import Foundation
import Testing

@testable import Folio

// 이의 제기는 카드, 카드를 이은 노트의 절, 카드의 출처 쪽을 맥락에 싣고 카드가 맞는지 묻는 글을 함께 넘긴다.
@MainActor
struct CardDisputeTests {
    @Test func theRequestCarriesTheCardItsNoteSectionAndItsSourcePage() throws {
        let workspace = try Workspace.scenario(.busyDay)
        let found = workspace.currentCourses.lazy.compactMap { course in
            workspace.study(of: course.id)?.allCards.first { $0.card.noteSection == "용어" }.map { (course, $0.card) }
        }.first
        var (course, card) = try #require(found)
        let lecture = try #require(course.file.materials.first { $0.path.hasSuffix("05_Matchings.pdf") })
        card.materialId = lecture.id
        card.page = 3

        let ask = try #require(CardDispute(workspace: workspace, courseId: course.id, card: card).ask)
        #expect(ask.question?.hasPrefix("이 카드가 맞는지 확인해 줘.") == true)
        #expect(ask.items.map(\.id) == ["card:\(card.id)", "note:\(try #require(card.noteId))#용어", "material:\(lecture.path)#page=3"])
        // 노트는 카드를 이은 절만 싣는다.
        let section = ask.items[1].text
        #expect(section.contains("## 용어") && section.contains("이웃 집합") && !section.contains("## 정리와 증명"))
        #expect(ask.items[0].text.contains("출처: \(lecture.path) 3쪽") && ask.items[2].images.count == 1)

        // 절을 찾지 못하면 노트 전체를 싣고, 출처가 없는 카드는 쪽을 싣지 않는다.
        card.noteSection = "없어진 절"
        card.materialId = nil
        card.page = nil
        let loose = try #require(CardDispute(workspace: workspace, courseId: course.id, card: card).ask)
        #expect(loose.items.map(\.id) == ["card:\(card.id)", "note:\(try #require(card.noteId))"])
        #expect(loose.items[1].text.contains("## 정리와 증명"))
    }
}
