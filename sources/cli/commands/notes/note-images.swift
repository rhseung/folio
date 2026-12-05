import ArgumentParser
import FolioActions
import FolioDomain
import Foundation

extension NoteCommand {
    struct Images: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: String(localized: .noteImagesAbstract),
            discussion: String(localized: .noteImagesDiscussion(ReadingLimit.imageEdge, ReadingLimit.images)))
        @OptionGroup var g: GlobalOptions
        @Argument(help: ArgumentHelp(String(localized: .noteImagesHelpNote), valueName: "note"), completion: Complete.notes) var note:
            String = ""
        @Option(help: ArgumentHelp(String(localized: .noteImagesHelpFile), valueName: "file")) var file: [String] = []
        @Option(help: ArgumentHelp(String(localized: .noteImagesHelpFrom(ReadingLimit.images)), valueName: "n")) var from: Int?
        @Option(help: ArgumentHelp(String(localized: .picturesHelpOut), valueName: "folder"), completion: .directory) var out: String?

        func run() throws {
            let ctx = try CLI.context(g)
            let r = Resolver(ctx)
            let query: FolioActions.NoteImages
            if note.contains("/") {
                let (c, _, path) = try r.notePath(note)
                query = FolioActions.NoteImages(course: c.id, note: path, file: file, from: from)
            } else {
                query = FolioActions.NoteImages(course: try r.course(note).id, note: nil, file: file, from: from)
            }
            try show(query, g, ctx: ctx, out: out)
        }
    }
}
