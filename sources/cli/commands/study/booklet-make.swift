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
            // 다시 그린 그림이나 증명 안의 그림이 있으면 여기서 PDF로 그려 빌드한다. 문제는 액션이 고르는 것과 같아야 하므로 같은
            // 액션이 고르게 한다. 고르지 못하면(빈 문제집, 정리 노트가 아닌 노트) 액션이 그 까닭을 알리게 둔다.
            if !g.dryRun {
                let store = try ctx.store(c.id)
                let make = BookletMake(course: c.id, note: id, kind: kind, sources: sources)
                var art = store.collectionArt()
                if let figures = try? make.proofFigures(ctx) { art.add(proofFigures: figures) }
                if !art.isEmpty, let files = try? make.files(ctx, art: art) {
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
