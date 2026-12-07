import FolioActions
import FolioDomain
import Foundation

extension FolioActions.NoteImages: QueryOutput {
    func say(_ shown: Shown, _ r: Resolver) throws {
        if shown.pictures.isEmpty { return FolioCLI.say(String(localized: .noteImagesNone).styled(.dim)) }
        for p in shown.pictures {
            FolioCLI.say(
                "\(p.index). ".styled(.dim) + (p.path ?? p.written)
                    + (p.path == nil ? "  " + String(localized: .noteImagesMissing).styled(.yellow) : ""))
            if let image = p.image { FolioCLI.say("   → \(image)".styled(.dim)) }
            if let problem = p.problem { FolioCLI.say("   \(problem)".styled(.yellow)) }
        }
        if let next = shown.next, let note = shown.note {
            let code = try r.course(id: course).code
            FolioCLI.say(
                String(localized: .readingNext("folio note images \(MaterialCommand.Read.quoted("\(code)/\(note)")) --from \(next)"))
                    .styled(.dim))
        }
    }
}
