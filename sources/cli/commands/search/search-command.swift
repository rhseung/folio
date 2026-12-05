import ArgumentParser
import FolioActions
import FolioDomain
import FolioIndex
import Foundation

struct SearchCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "search", abstract: String(localized: .searchAbstract), discussion: String(localized: .searchDiscussion))
    @OptionGroup var g: GlobalOptions
    @Argument(help: ArgumentHelp(String(localized: .searchHelpWords), valueName: "word")) var words: [String]
    @Option(help: ArgumentHelp(String(localized: .searchHelpCourse), valueName: "course"), completion: .custom(Complete.courses))
    var course: [String] = []
    @Option(help: ArgumentHelp(String(localized: .searchHelpSemester), valueName: "semester"), completion: .custom(Complete.semesters))
    var semester: String?
    @Option(help: ArgumentHelp(String(localized: .searchHelpKind))) var kind: [SearchKind] = []
    @Option(help: ArgumentHelp(String(localized: .searchHelpLimit))) var limit = 60
    @Flag(help: ArgumentHelp(String(localized: .commonHelpLines))) var lines = false

    func run() throws {
        let ctx = try CLI.context(g)
        let r = Resolver(ctx)
        let query = FolioActions.SearchItems(
            words: words.joined(separator: " "), course: try course.map { try r.course($0).id },
            semester: try semester.map { try r.semester($0).id }, kind: kind, limit: limit)
        try show(query, g, lines: lines, ctx: ctx)
    }
}
