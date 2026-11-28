import FolioActions
import FolioDomain
import Foundation

extension BookletShow: QueryOutput {
    func say(_ out: Summary, _ r: Resolver) throws {
        courseHeader(try r.course(id: course), catalog: try? r.ctx.catalog())
        let stage = ProblemKind(rawValue: out.kind)?.stage.label ?? out.kind
        FolioCLI.say(String(localized: .bookletShowTitle(out.note, stage)).styled(.bold))
        FolioCLI.say(
            (out.englishTitle.map { String(localized: .bookletShowEnglishTitle($0)) } ?? String(localized: .bookletShowNoEnglishTitle))
                .styled(.dim))
        if let made = out.booklet {
            FolioCLI.say(String(localized: .bookletShowMade(made.graded, made.problems, made.file ?? "")).styled(.dim))
        } else {
            FolioCLI.say(String(localized: .bookletShowNotMade).styled(.dim))
        }
        FolioCLI.say("")
        var sources = Table(header: [String(localized: .bookletShowHeaderSource), String(localized: .bookletShowHeaderSets), ""])
        for s in out.sources {
            sources.rows.append([
                s.source + (s.isDefault ? "" : " " + String(localized: .bookletShowOff)), s.sets.joined(separator: ", "),
                String(localized: .bookletShowCount(s.count)),
            ])
        }
        sources.print()
        guard !out.problems.isEmpty else { return }
        FolioCLI.say("")
        var problems = Table(
            header: ["", String(localized: .bookletShowHeaderSource), String(localized: .bookletShowHeaderProblem)], shrink: [2])
        for p in out.problems {
            let mark = out.booklet == nil ? p.isDefault : p.inBooklet
            let name = "\(p.set) \(p.number)"
            problems.rows.append([
                mark ? "✓" : "", p.source, p.needsEnglish ? name + " " + String(localized: .bookletShowNoEnglish).styled(.dim) : name,
            ])
        }
        problems.print()
        footer(out.problems.count)
    }
}
