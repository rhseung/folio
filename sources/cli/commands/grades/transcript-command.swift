import ArgumentParser
import FolioActions
import FolioDomain
import Foundation

struct TranscriptCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "transcript", abstract: String(localized: .transcriptAbstract),
        subcommands: subcommandTypes)

    static func print(_ rows: [TranscriptRow], semester: Bool) {
        var t = Table(
            header: (semester ? [String(localized: .transcriptHeaderSemester)] : []) + [
                String(localized: .transcriptHeaderCourse), String(localized: .transcriptHeaderName),
                String(localized: .transcriptHeaderCredits), String(localized: .transcriptHeaderMode),
                String(localized: .transcriptHeaderGrade),
            ], shrink: [semester ? 2 : 1])
        for x in rows {
            t.rows.append(
                (semester ? [x.semester] : []) + [
                    x.code, x.title, x.credits.formatted(), x.gradingMode.rawValue.toned(x.gradingMode.tone), grade(x),
                ])
        }
        t.print()
        footer(rows.count)
    }

    // 재수강으로 밀려난 성적은 R과 함께, 가정 성적은 예상으로, 재수강 예정은 그 학기와 함께 적는다.
    static func grade(_ x: TranscriptRow) -> String {
        var text = x.grade ?? x.expectedGrade.map { String(localized: .transcriptGradeExpected($0)).styled(.dim) } ?? "-"
        if x.replaced { text = String(localized: .transcriptGradeReplaced(x.grade ?? "-")) }
        if let retake = x.retake { text += "  " + String(localized: .transcriptRetakePlanned(retake)).styled(.dim) }
        return text
    }
}
