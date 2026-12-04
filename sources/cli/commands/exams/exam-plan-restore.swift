import ArgumentParser
import FolioActions
import FolioCore
import FolioDomain
import Foundation

extension ExamCommand.Plan {
    struct Restore: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "restore", abstract: String(localized: .examPlanRestoreAbstract),
            discussion: String(localized: .examPlanRestoreDiscussion))
        @OptionGroup var g: GlobalOptions
        @Argument(help: ArgumentHelp(String(localized: .commonHelpExam), valueName: "exam"), completion: Complete.exams) var exam: String
        @Argument(help: ArgumentHelp(String(localized: .commonHelpItem), valueName: "items")) var items: [String] = []
        @Option(help: ArgumentHelp(String(localized: .examPlanRestoreHelpDay), valueName: "date")) var day: LocalDate?

        func run() throws {
            let ctx = try CLI.context(g)
            let r = Resolver(ctx)
            let (c, name) = try r.split(exam)
            let e = try r.exam(name, in: c)
            let removed = e.plan.filter(\.isRemoved)
            let picked = try r.many(items, from: removed.map { c.file.title(of: $0) }, what: ItemKind.examPlanItem.noun).map {
                try r.planItem($0, in: e, course: c, removed: true)
            }
            try perform(spec: ExamPlanRestore(course: c.id, exam: e.id, items: picked.map(\.id), day: day), g, ctx: ctx)
        }
    }
}
