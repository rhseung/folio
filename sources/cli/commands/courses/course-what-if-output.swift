import FolioActions
import FolioDomain
import Foundation

extension CourseWhatIf: QueryOutput {
    func say(_ rows: [Row], _ r: Resolver) throws {
        var t = Table(header: [
            String(localized: .courseWhatIfHeaderGrade), String(localized: .courseWhatIfHeaderSemester),
            String(localized: .courseWhatIfHeaderCumulative), String(localized: .gpaHeaderPercentile),
            String(localized: .courseWhatIfHeaderScholarship), String(localized: .courseWhatIfHeaderRetake),
        ])
        for row in rows {
            t.rows.append([
                row.grade, GPACalculator.label(row.semesterGpa), GPACalculator.label(row.cumulativeGpa),
                row.percentile.map { PercentileRule.label($0) } ?? "-",
                row.failing.isEmpty ? "" : String(localized: .courseWhatIfFailing(row.failing.joined(separator: ", "))).toned(.bad),
                row.canRetake ? String(localized: .courseWhatIfCanRetake) : "",
            ])
        }
        t.print()
    }
}
