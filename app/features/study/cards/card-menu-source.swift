import FolioAI
import FolioActions
import FolioDomain
import SwiftUI

@MainActor
struct CardMenuSource: ItemMenuSource {
    let workspace: Workspace
    let courseId: UUID
    let card: StudyCard
    let openLink: OpenLinkAction
    let sheets: ItemSheetsAction
    // Claude 패널을 여는 길이다. 패널이 없는 자리(시트)의 메뉴에서는 이의 제기가 꺼진다.
    var ask: (@MainActor (ContextAsk) -> Void)?

    var commands: [CardMenuCommand] {
        CardMenuCommand.commands(hasNote: workspace.course(courseId)?.file.hasSource(card) ?? false)
    }

    func row(_ command: CardMenuCommand) -> MenuRow {
        switch command {
        case .source:
            MenuRow(
                command, .noteCardsOpenSection, "arrow.up.forward",
                .action { if let link = workspace.sourceLink(of: card, in: courseId) { openLink(link, in: .beside, course: courseId) } })
        case .flip:
            MenuRow(
                command, .unitsFlip, "rectangle.on.rectangle", .action { sheets.present(.flipCards(course: courseId, unit: card.unitId)) })
        case .edit:
            .edit(command) { sheets.present(.card(course: courseId, draft: CardDraft(card))) }
        case .dispute:
            MenuRow(
                command, .cardsDispute, "exclamationmark.bubble", disabled: ask == nil,
                .action { if let request = CardDispute(workspace: workspace, courseId: courseId, card: card).ask { ask?(request) } })
        case .share:
            .share(command, AppLink(.card, card.id), course: courseId)
        case .remove:
            .remove(command) { sheets.confirm(workspace.ask(CardRemove(course: courseId, unit: card.unitId, card: card.id))) }
        }
    }
}
