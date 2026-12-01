import FolioDomain
import SwiftUI

struct CardMenu: View {
    @Environment(Workspace.self) private var workspace
    @Environment(\.itemSheets) private var sheets
    @Environment(\.askClaude) private var askClaude
    @Environment(\.openLink) private var openLink
    let courseId: UUID
    let card: StudyCard

    var body: some View {
        ItemMenu(
            source: CardMenuSource(workspace: workspace, courseId: courseId, card: card, openLink: openLink, sheets: sheets, ask: askClaude)
        )
    }
}
