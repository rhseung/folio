import FolioDomain
import SwiftUI

struct CourseInfo: View {
    @Environment(\.accent) private var accent
    @Bindable var model: CourseModel
    let course: LoadedCourse

    var body: some View {
        let file = course.file
        let now = model.workspace.now
        let score = model.score(file)
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            Text(model.infoLine(file)).foregroundStyle(Theme.Palette.textTertiary)
            StatGroup(items: model.stats(file, study: model.study, suggested: model.suggested(course, now: now), now: now))
            if !file.components.isEmpty {
                Block(String(localized: .courseSectionGrades), note: String(localized: .courseRemainingWeight(score.remainingPercent))) {
                    Card {
                        FormRow(label: String(localized: .courseSecured)) { Text(score.secured.oneDecimal).sensitive() }
                        FormRow(label: String(localized: .courseProjectedTitle), last: true) {
                            Text(score.projected.map(\.oneDecimal) ?? "-").sensitive()
                        }
                    }
                }
            }
            InfoBlocks(workspace: model.workspace, course: course)
        }
    }
}
