import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class CardsModel {
    struct Group: Identifiable {
        var unit: FolioDomain.Unit
        var depth: Int
        var cards: [CourseStudy.CardRecord]
        var note: String
        var id: UUID { unit.id }
    }

    let workspace: Workspace
    let courseId: UUID
    var onlyUnknown = false
    private(set) var changed: Set<UUID> = []

    init(workspace: Workspace, courseId: UUID) {
        self.workspace = workspace
        self.courseId = courseId
    }

    var study: CourseStudy? { workspace.study(of: courseId) }

    var subtitle: String {
        let cards = study?.allCards ?? []
        let wrong = cards.filter(\.status.needsWork).count
        return ([String(localized: .cardsCount(cards.count))] + (wrong > 0 ? [String(localized: .cardsUnknownCount(wrong))] : []))
            .joined(separator: ", ")
    }

    var isEmpty: Bool { study?.allCards.isEmpty ?? true }

    var filterOptions: [(Bool, String)] { [(false, String(localized: .solveFilterAll)), (true, String(localized: .cardsUnknown))] }

    // 카드가 없는 단원은 숨기지 않는다. 단원마다 카드를 더할 자리가 있어야 하기 때문이다. 모르는 카드만 볼 때는 숨긴다.
    var groups: [Group] {
        guard let study else { return [] }
        return UnitTree.outline(study.file.units).compactMap { row in
            let all = study.cards(of: row.unit.id)
            let cards = onlyUnknown ? all.filter(\.status.needsWork) : all
            if onlyUnknown, cards.isEmpty { return nil }
            let unknown = all.filter(\.status.needsWork).count
            let note = ([String(localized: .cardsCount(all.count))] + (unknown > 0 ? [String(localized: .cardsUnknownCount(unknown))] : []))
                .joined(separator: ", ")
            return Group(unit: row.unit, depth: row.depth, cards: cards, note: note)
        }
    }

    func mark(_ r: CourseStudy.CardRecord) -> (text: String, tone: Tone)? { r.status.cardMark }

    var changeKey: [Int] { [workspace.notesRevision, workspace.studyRevision] }

    // 원본 노트를 모두 읽으므로 main actor 밖에서 센다.
    func loadChanged() async {
        guard let course = workspace.course(courseId), let study else { return }
        let (store, file) = (course.store, course.file)
        changed = await Task.detached(priority: .userInitiated) { Workspace.changedCardSources(store, file: file, study: study) }.value
    }
}
