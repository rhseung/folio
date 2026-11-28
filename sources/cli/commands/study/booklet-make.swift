import ArgumentParser
import FolioActions
import FolioDomain
import FolioStorage
import Foundation

extension BookletCommand {
    struct Make: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: String(localized: .bookletMakeAbstract), discussion: String(localized: .bookletMakeDiscussion))
        @OptionGroup var g: GlobalOptions
        @Argument(help: ArgumentHelp(String(localized: .bookletHelpNote), valueName: "note"), completion: Complete.ref(.note))
        var note: String
        @Argument(help: ArgumentHelp(String(localized: .bookletHelpKind), valueName: "kind")) var kind: ProblemKind
        @Option(name: .customLong("source"), help: ArgumentHelp(String(localized: .bookletMakeHelpSource), valueName: "source"))
        var sources: [BookletSource] = []
        @Flag(help: ArgumentHelp(String(localized: .problemCollectHelpOverwrite))) var overwrite = false

        func run() throws {
            let ctx = try CLI.context(g)
            let r = Resolver(ctx)
            let (c, noteName) = try r.split(note)
            let id = try r.id(.note, noteName, in: c)
            var pdfs: (problems: URL, solutions: URL)?
            // 다시 그린 그림이 있으면 여기서 PDF로 그려 빌드한다. 문제는 액션이 고르는 것과 같아야 하므로 dry-run으로 먼저 고르게 한다.
            if !g.dryRun {
                let store = try ctx.store(c.id)
                let art = store.collectionArt()
                if !art.isEmpty {
                    let files = try BookletMake(course: c.id, note: id, kind: kind, sources: sources).files(ctx, art: art)
                    pdfs = try files.build(at: ctx.now, calendar: ctx.calendar)
                }
            }
            try perform(
                spec: BookletMake(
                    course: c.id, note: id, kind: kind, sources: sources, problems: [], pdf: pdfs?.problems.path,
                    solutionsPDF: pdfs?.solutions.path, overwrite: overwrite), g, ctx: ctx)
        }
    }
}
