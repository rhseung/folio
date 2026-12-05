import FolioActions
import Foundation

extension FolioActions.NoteFormatGuide: QueryOutput {
    func say(_ text: String, _ r: Resolver) throws { FolioCLI.say(text) }
}
