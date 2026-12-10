import FolioActions
import FolioCore
import FolioDomain
import Foundation
import Observation

// 성적 화면의 재수강, 성적별 비교, 장학금, 앞으로 할 학사 일이다. 계산은 `FolioDomain`이 하고 여기서는 문구로 바꾼다.
@MainActor @Observable
final class GradeOutlookModel {
    let workspace: Workspace
    var whatIfPick: UUID?
    var editing: ScholarshipSheetModel?
    var pending: PendingAction?

    init(workspace: Workspace) { self.workspace = workspace }

    private var transcript: Transcript { workspace.transcript }
    private var catalog: Catalog { workspace.catalog }
    private var courses: [Course] { workspace.allCourses }

    static func term(_ year: Int, _ term: Term) -> String { String(localized: .gradesOutlookTerm(String(year), term.label)) }

    private func gpa(_ s: GPACalculator.Summary) -> String { GPACalculator.label(s.gpa) }

    // MARK: Retakes

    struct RetakeLine: Identifiable {
        let id: UUID
        let title: String
        let detail: String
        let before: String
        let after: String
        let afterDetail: String
        let warning: String?
    }

    var retakes: [RetakeLine] {
        RetakeOutlook.outlooks(courses: courses, transcript: transcript, catalog: catalog).map { outlook in
            let first = catalog.grade(outlook.original.finalGrade)?.symbol ?? String(localized: .gradesInProgress)
            var parts = [String(localized: .gradesRetakeFirstGrade(first))]
            if let retake = outlook.retake {
                parts.append(String(localized: .gradesRetakeLinked(retake.title)))
            } else if let plan = outlook.plan {
                let term = Self.term(plan.year, plan.term)
                parts.append(
                    plan.code.map { String(localized: .gradesRetakePlannedAs(term, $0)) } ?? String(localized: .gradesRetakePlanned(term)))
            }
            let known = outlook.retake.flatMap { catalog.grade($0.finalGrade) } != nil
            return RetakeLine(
                id: outlook.id, title: outlook.original.title, detail: parts.joined(separator: ", "), before: gpa(outlook.before),
                after: gpa(outlook.after),
                afterDetail: known
                    ? String(localized: .gradesRetakeAfterKnown(outlook.assumed?.symbol ?? "-"))
                    : String(localized: .gradesRetakeAfterAssumed(outlook.assumed?.symbol ?? "-")),
                warning: outlook.refusal.map(Self.reason))
        }
    }

    static func reason(_ refusal: RetakeRule.Refusal) -> String {
        switch refusal {
        case .originalTooHigh: String(localized: .gradesRetakeTooHigh)
        case .overCap: String(localized: .gradesRetakeOverCap)
        case .modeDiffers: String(localized: .gradesRetakeModeDiffers)
        }
    }

    // MARK: What-if

    var whatIfOptions: [(UUID?, String)] {
        guard let semester = workspace.currentSemester else { return [] }
        return courses.filter { $0.semesterId == semester.id }.sorted { $0.title < $1.title }.map { (Optional($0.id), $0.title) }
    }

    // 고르지 않았으면 성적이 아직 없는 첫 과목이다.
    var whatIfCourse: UUID? {
        get {
            let ids = whatIfOptions.compactMap(\.0)
            if let whatIfPick, ids.contains(whatIfPick) { return whatIfPick }
            return ids.first { id in courses.first { $0.id == id }?.finalGrade == nil } ?? ids.first
        }
        set { whatIfPick = newValue }
    }

    struct WhatIfLine: Identifiable {
        let id: UUID
        let grade: String
        let term: String
        let total: String
        let percentile: String
        let failing: String?
        // 성적 아래에 적는 한 줄이다. 지금 성적인지, 미달하는 장학금, 재수강할 수 있는지다.
        let note: String?
    }

    var whatIf: [WhatIfLine] {
        guard let id = whatIfCourse, let course = courses.first(where: { $0.id == id }) else { return [] }
        let now = course.finalGrade ?? course.expectedGrade
        return GradeWhatIf.rows(course: id, courses: courses, transcript: transcript, catalog: catalog).map { row in
            let failing = row.failing.isEmpty ? nil : row.failing.map(\.name).joined(separator: ", ")
            let notes = [
                row.grade.id == now ? String(localized: .gradesWhatIfNow) : nil,
                failing.map { String(localized: .gradesWhatIfFailing($0)) },
                row.canRetake ? String(localized: .gradesWhatIfCanRetake) : nil,
            ]
            .compactMap { $0 }
            return WhatIfLine(
                id: row.id, grade: row.grade.symbol, term: gpa(row.semester), total: gpa(row.cumulative),
                percentile: PercentileRule.label(row.percentile), failing: failing,
                note: notes.isEmpty ? nil : notes.joined(separator: ", "))
        }
    }

    // MARK: Scholarships

    struct TermLine: Identifiable {
        let id: UUID
        let title: String
        let detail: String
        let verdict: String
        let tone: Tone
    }

    struct ScholarshipLine: Identifiable {
        let id: UUID
        let scholarship: Scholarship
        let rule: String
        let failures: String
        let tone: Tone
        let terms: [TermLine]
    }

    var scholarships: [ScholarshipLine] {
        ScholarshipStanding.standings(
            transcript.scholarships, semesters: transcript.semesters, courses: courses, catalog: catalog,
            percentile: transcript.percentile
        )
        .map { standing in
            let s = standing.scholarship
            let failures =
                s.maxFailures.map { String(localized: .gradesScholarshipFailuresOf(standing.failures, $0)) }
                ?? String(localized: .gradesScholarshipFailures(standing.failures))
            return ScholarshipLine(
                id: s.id, scholarship: s, rule: Self.rule(s),
                failures: standing.isLost
                    ? String(localized: .gradesScholarshipLost(failures))
                    : standing.wouldBeLost && !standing.isLost ? String(localized: .gradesScholarshipAtRisk(failures)) : failures,
                tone: standing.isLost ? .danger : standing.wouldBeLost || standing.failures > 0 ? .warning : .plain,
                terms: standing.terms.reversed().map { term in
                    let short = term.shortfalls.map { shortfall in
                        shortfall == .grade
                            ? String(localized: .gradesScholarshipShortGrade) : String(localized: .gradesScholarshipShortCredits)
                    }
                    .joined(separator: ", ")
                    let verdict = term.passes ? String(localized: .gradesScholarshipPass) : short
                    return TermLine(
                        id: term.id, title: term.semester.title,
                        detail: String(
                            localized: .gradesScholarshipTermDetail(
                                gpa(term.summary), PercentileRule.label(term.percentile), term.summary.totalCredits.formatted())),
                        verdict: term.expected ? String(localized: .gradesScholarshipExpected(verdict)) : verdict,
                        tone: term.passes ? (term.expected ? .plain : .success) : (term.expected ? .warning : .danger))
                })
        }
    }

    static func rule(_ s: Scholarship) -> String {
        var grade: [String] = []
        if let gpa = s.minGPA { grade.append(String(localized: .gradesScholarshipRuleGpa(gpa.formatted()))) }
        if let percentile = s.minPercentile { grade.append(String(localized: .gradesScholarshipRulePercentile(percentile.formatted()))) }
        var parts = grade.isEmpty ? [] : [grade.joined(separator: String(localized: .gradesScholarshipRuleOr))]
        if s.minCredits > 0 { parts.append(String(localized: .gradesScholarshipRuleCredits(s.minCredits.formatted()))) }
        return parts.isEmpty ? String(localized: .gradesScholarshipRuleNone) : parts.joined(separator: ", ")
    }

    func add() { editing = ScholarshipSheetModel(workspace: workspace, scholarship: nil) }

    func edit(_ line: ScholarshipLine) { editing = ScholarshipSheetModel(workspace: workspace, scholarship: line.scholarship) }

    func remove(_ line: ScholarshipLine) { pending = workspace.ask(ScholarshipRemove(name: line.scholarship.name)) }

    // MARK: Agenda

    struct AgendaGroup: Identifiable {
        let id: String
        let title: String
        let lines: [String]
    }

    var agenda: [AgendaGroup] {
        SemesterAgenda.upcoming(courses: courses, transcript: transcript, after: workspace.today).map { group in
            AgendaGroup(
                id: "\(group.year)-\(group.term.rawValue)", title: Self.term(group.year, group.term), lines: group.items.map(\.text))
        }
    }

    var leaves: String? {
        let away = transcript.semesters.filter(\.isLeave).sorted { $0.order < $1.order }
        guard let first = away.first, let last = away.last else { return nil }
        let reason = first.leave ?? ""
        return first.id == last.id
            ? String(localized: .gradesAgendaLeaveOne(first.title, reason))
            : String(localized: .gradesAgendaLeave(first.title, last.title, reason))
    }
}
