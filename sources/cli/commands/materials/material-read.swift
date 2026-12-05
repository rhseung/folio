import ArgumentParser
import FolioActions
import FolioDomain
import FolioStorage
import Foundation

extension MaterialCommand {
    struct Read: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: String(localized: .materialReadAbstract),
            discussion: String(
                localized: .materialReadDiscussion(ReadingLimit.pages, ReadingLimit.pageText, ReadingLimit.titles, ReadingLimit.images)))
        @OptionGroup var g: GlobalOptions
        @Argument(help: ArgumentHelp(String(localized: .commonHelpMaterial), valueName: "material"), completion: Complete.materials)
        var material: String = ""
        @Option(help: ArgumentHelp(String(localized: .materialReadHelpPages), valueName: "pages")) var pages: String?
        @Flag(help: ArgumentHelp(String(localized: .materialReadHelpTitles))) var titles = false
        @Flag(help: ArgumentHelp(String(localized: .materialReadHelpImages(ReadingLimit.images)))) var images = false
        @Option(help: ArgumentHelp(String(localized: .picturesHelpOut), valueName: "folder"), completion: .directory) var out: String?

        func run() throws {
            let ctx = try CLI.context(g)
            let r = Resolver(ctx)
            let (c, name) = try r.split(material)
            let query = FolioActions.MaterialRead(
                course: c.id, material: try r.material(name, in: c).id, pages: pages, titles: titles, images: images)
            try show(query, g, ctx: ctx, out: out)
        }

        static func quoted(_ s: String) -> String { s.contains(" ") ? "\"\(s)\"" : s }
    }
}
