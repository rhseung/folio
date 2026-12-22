import FolioActions
import FolioDomain
import Foundation

extension SemesterShow: QueryOutput {
    func say(_ s: Semester, _ r: Resolver) throws {
        FolioCLI.say(
            (s.folder?.name ?? s.source ?? String(localized: .semesterRecognized)).styled(.bold)
                + "  \(s.year) \(s.term.rawValue)".styled(.dim))
        FolioCLI.say(String(localized: .semesterShowStart(s.start?.description ?? "-")))
        FolioCLI.say(String(localized: .semesterShowEnd(s.end?.description ?? "-")))
        if let leave = s.leave { FolioCLI.say(String(localized: .semesterListLeave(leave))) }
        if let w = s.midtermWeek { FolioCLI.say(String(localized: .semesterShowMidterm(w))) }
        if let w = s.finalWeek { FolioCLI.say(String(localized: .semesterShowFinal(w))) }
        let all = try r.courses
        let courses = all.filter { $0.course.semesterId == s.id }
        if !courses.isEmpty {
            FolioCLI.say(String(localized: .semesterShowCourses))
            for c in courses { FolioCLI.say("    " + "●".course(c.color) + " \(c.tag) \(c.course.title)") }
        }
        guard let transcript = try? r.ctx.transcript() else { return }
        let agenda = SemesterAgenda.items(year: s.year, term: s.term, courses: all.map(\.course), transcript: transcript)
        if !agenda.isEmpty { FolioCLI.say(String(localized: .semesterShowAgenda)) }
        for item in agenda {
            switch item {
            case .retake(let course, let code):
                let tag = all.first { $0.id == course.id }?.tag ?? ""
                FolioCLI.say(
                    "    "
                        + (code.map { String(localized: .semesterShowRetakeAs("\(tag) \(course.title)", $0)) }
                            ?? String(localized: .semesterShowRetake("\(tag) \(course.title)"))))
            case .scholarshipReview(let scholarship, let graded):
                FolioCLI.say("    " + String(localized: .semesterShowScholarshipReview(scholarship.name, graded.name)))
            }
        }
    }
}
