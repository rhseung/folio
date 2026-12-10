import FolioActions
import FolioDomain
import Foundation

extension ScholarshipList: QueryOutput {
    func say(_ rows: [Row], _ r: Resolver) throws {
        if rows.isEmpty { return FolioCLI.say(String(localized: .scholarshipListEmpty).styled(.dim)) }
        for row in rows {
            let limit =
                row.maxFailures.map { String(localized: .scholarshipListFailuresOf(row.failures, $0)) }
                ?? String(localized: .scholarshipListFailures(row.failures))
            FolioCLI.say(row.name.styled(.bold) + "  " + limit.toned(row.lost ? .bad : row.failures > 0 ? .caution : .muted))
            var t = Table(header: [
                String(localized: .gpaHeaderSemester), String(localized: .gpaHeaderTotalCredits), "GPA",
                String(localized: .gpaHeaderPercentile), String(localized: .scholarshipListHeaderVerdict),
            ])
            for term in row.terms {
                let verdict =
                    term.passes
                    ? String(localized: .scholarshipListPass).toned(.good)
                    : term.shortfalls.map {
                        $0 == "grade" ? String(localized: .scholarshipListShortGrade) : String(localized: .scholarshipListShortCredits)
                    }
                    .joined(separator: ", ").toned(.bad)
                t.rows.append([
                    term.semester, term.credits.formatted(), GPACalculator.label(term.gpa),
                    term.percentile.map { PercentileRule.label($0) } ?? "-",
                    verdict + (term.expected ? " " + String(localized: .scholarshipListExpected).styled(.dim) : ""),
                ])
            }
            t.print()
        }
    }
}
