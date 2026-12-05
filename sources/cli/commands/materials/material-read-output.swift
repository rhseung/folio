import FolioActions
import FolioDomain
import Foundation

extension FolioActions.MaterialRead: QueryOutput {
    func say(_ shown: Reading, _ r: Resolver) throws {
        let titles = titles ?? false, images = images ?? false
        FolioCLI.say(String(localized: .materialReadHeader(shown.path, shown.pageCount, shown.first, shown.last)).styled(.bold))
        if let outline = shown.outline, !outline.isEmpty {
            FolioCLI.say(String(localized: .materialReadOutline).styled(.dim))
            for b in outline { FolioCLI.say(String(repeating: "  ", count: b.depth + 1) + "\(b.title)  " + "p.\(b.page)".styled(.dim)) }
        }
        for p in shown.pages {
            FolioCLI.say(
                "p.\(p.page)".styled(.cyan) + "  " + (p.title ?? "").styled(.bold)
                    + (titles ? "  " + String(localized: .materialReadWords(p.words)).styled(.dim) : ""))
            if let text = p.text { FolioCLI.say(text.isEmpty ? String(localized: .materialReadNoText).styled(.dim) : text) }
            if let image = p.image { FolioCLI.say("  → \(image)".styled(.dim)) }
        }
        if let next = shown.next {
            let code = try r.course(id: course).code
            var line = "folio material read \(MaterialCommand.Read.quoted("\(code)/\(shown.path)")) --pages \(next)"
            if titles { line += " --titles" }
            if images { line += " --images" }
            FolioCLI.say(String(localized: .readingNext(line)).styled(.dim))
        }
    }
}
