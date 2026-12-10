import FolioActions
import FolioCore
import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class GradesModel {
    let workspace: Workspace
    // 끄는 동안에는 화면 값만 바꾸고, 멈춘 뒤 한 번 저장한다. 끌 때마다 쓰면 transcript.json을 연달아 쓴다.
    private var draftTarget: Double?
    private var savingTarget: Task<Void, Never>?

    var target: Double {
        get { draftTarget ?? workspace.transcript.targetGPA ?? Transcript.defaultTargetGPA }
        set {
            draftTarget = newValue
            savingTarget?.cancel()
            savingTarget = Task { [weak self] in
                try? await Task.sleep(for: SavePause.delay)
                guard let self, !Task.isCancelled else { return }
                if newValue != workspace.transcript.targetGPA { workspace.run(TranscriptTarget(gpa: newValue)) }
                draftTarget = nil
            }
        }
    }
    var targetProgram: UUID? { didSet { if targetProgram != oldValue { remainingCredits = nil } } }
    var remainingCredits: Double?
    var expanded: UUID?

    init(workspace: Workspace) { self.workspace = workspace }

    enum Series { case semester, cumulative }

    struct Point: Identifiable {
        var id: String { "\(series)-\(label)" }
        let label: String
        let series: Series
        let gpa: Double
        var credits: Double = 0
        var simulated = false
    }

    struct SemesterRow {
        let semester: Semester
        let summary: GPACalculator.Summary
        let members: [Course]
        let enrolled: Double
        let inProgress: Bool
        // 가정 성적까지 넣은 평점이다. 확정 평점과 같으면 nil이다.
        var expected: String?
        var percentile: String?
        var leave: String?
        // 학기 이름 아래의 한 줄이다. 휴학 사유, 예상 평점, 백분위를 글로 잇는다.
        var note: String? {
            let parts = [leave, expected, percentile].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        }
    }

    var catalog: Catalog { workspace.catalog }
    // 평점은 재수강으로 밀려난 성적을 뺀 목록으로 센다. 과목을 늘어놓을 때는 파일의 성적 그대로인 `listed`를 쓴다.
    var courses: [Course] { workspace.settledCourses }
    var listed: [Course] { workspace.allCourses }
    var expectedCourses: [Course] { workspace.expectedCourses }
    var semesters: [Semester] { workspace.transcript.semesters.sorted { $0.order < $1.order } }
    var programs: [StudentProgram] { workspace.transcript.graduation.programs }
    var cumulative: GPACalculator.Summary { GPACalculator.cumulative(semesters: semesters, courses: courses, catalog: catalog) }
    var maxPoints: Double { catalog.maxPoints }

    var subtitle: String { String(localized: .gradesSubtitle(catalog.maxPoints.formatted())) }

    var stats: [StatGroup.Item] {
        let cumulative = cumulative
        let current = workspace.currentSemester.map { GPACalculator.semester($0, courses: courses, catalog: catalog) }
        let currentCredits = workspace.currentSemester.map { s in courses.filter { $0.semesterId == s.id }.map(\.credits).reduce(0, +) }
        let major = GPACalculator.major(courses: courses, catalog: catalog)
        return [
            .init(
                title: String(localized: .gradesCumulativeGpa), value: Self.gpa(cumulative),
                detail: String(localized: .gradesEffectiveCredits(cumulative.effectiveCredits.formatted())), sensitive: true)
        ]
            + (programs.isEmpty
                ? [
                    .init(
                        title: String(localized: .gradesMajorGpa), value: Self.gpa(major), detail: Self.credits(major.effectiveCredits),
                        sensitive: true)
                ]
                : programs.map { p in
                    let s = GPACalculator.program(p.codeId, courses: courses, catalog: catalog)
                    return .init(title: programGPA(p), value: Self.gpa(s), detail: Self.credits(s.effectiveCredits), sensitive: true)
                }) + [
                .init(
                    title: String(localized: .gradesTotalCredits), value: cumulative.totalCredits.formatted(),
                    detail: String(localized: .gradesTotalCreditsDetail)),
                .init(
                    title: workspace.currentSemester?.title ?? String(localized: .gradesThisSemester),
                    value: currentCredits.map(Self.credits) ?? "-",
                    detail: current?.gpa == nil ? String(localized: .gradesInProgress) : Self.gpa(current!), sensitive: current?.gpa != nil),
            ]
    }

    func programGPA(_ p: StudentProgram) -> String { String(localized: .gradesProgramGpa(p.title(in: catalog))) }

    // MARK: Goal

    var goal: GPACalculator.Summary {
        targetProgram.map { GPACalculator.program($0, courses: courses, catalog: catalog) } ?? cumulative
    }

    var remainingDefault: Double {
        targetProgram.map { GPACalculator.programRemaining($0, courses: courses, catalog: catalog) }
            ?? max(
                0,
                workspace.transcript.graduation.totalCredits
                    - GPACalculator.graduation(semesters: semesters, courses: courses, catalog: workspace.requirementCatalog).counted)
    }

    var remaining: Double {
        get { remainingCredits ?? remainingDefault }
        set { remainingCredits = newValue }
    }

    var targetOptions: [(UUID?, String)] {
        [(UUID?.none, String(localized: .gradesCumulativeGpa))] + programs.map { (Optional($0.codeId), programGPA($0)) }
    }

    var goalNow: String { String(localized: .gradesGoalNow(Self.gpa(goal))) }

    var remainingDetail: String {
        String(localized: targetProgram == nil ? .gradesGoalRemainingGraduation : .gradesGoalRemainingProgram)
    }

    var need: Double? { GPACalculator.requiredAverage(target: target, current: goal, remainingCredits: remaining) }
    var unreachable: Bool { (need ?? 0) > catalog.maxPoints }
    var needText: String { need.map { $0.formatted(.number.precision(.fractionLength(3))) } ?? "-" }
    var needDetail: String? { unreachable ? String(localized: .gradesGoalUnreachable(catalog.maxPoints.formatted())) : nil }

    // MARK: Semesters

    var semesterRows: [SemesterRow] {
        let (courses, expected, rule) = (courses, expectedCourses, workspace.transcript.percentile)
        return semesters.reversed().map { s in
            let sum = GPACalculator.semester(s, courses: courses, catalog: catalog)
            let guess = GPACalculator.semester(s, courses: expected, catalog: catalog)
            let members = listed.filter { $0.semesterId == s.id }.sorted { $0.title < $1.title }
            let enrolled = members.map(\.credits).reduce(0, +)
            return SemesterRow(
                semester: s, summary: sum, members: members, enrolled: enrolled,
                inProgress: s.term != .credited && sum.gpa == nil && sum.totalCredits == 0 && enrolled > 0,
                expected: guess.gpa != sum.gpa ? guess.gpa.map { String(localized: .gradesExpectedGpa(GPACalculator.label($0))) } : nil,
                percentile: s.term == .credited
                    ? nil
                    : (sum.gpa ?? guess.gpa).map {
                        String(localized: .gradesPercentileValue(PercentileRule.label(rule.percentile(gpa: $0))))
                    },
                leave: s.leave.map { String(localized: .gradesLeave($0)) })
        }
    }

    // 과목 줄의 성적 칸이다. 재수강으로 밀려난 성적은 R이고, 성적이 없는 과목은 가정 성적을 예상으로 적는다.
    func gradeText(_ c: Course) -> (text: String, known: Bool) {
        if let standing = standings[c.id], case .replaced = standing { return (LetterGrade.replaced.symbol, true) }
        if let grade = catalog.grade(c.finalGrade) { return (grade.symbol, true) }
        if let guess = catalog.grade(c.expectedGrade) { return (String(localized: .gradesExpectedGrade(guess.symbol)), false) }
        return (String(localized: .gradesInProgress), false)
    }

    private var standings: [UUID: RetakeStanding] { RetakeStanding.standings(of: listed, catalog: catalog) }

    // 과목 이름 아래의 줄이다. 평가 방식에 재수강 사정을 잇는다.
    func memberDetail(_ c: Course) -> String {
        var parts = [c.gradingMode.label]
        if case .replaced(let by) = standings[c.id], let other = listed.first(where: { $0.id == by }) {
            let first = catalog.grade(c.finalGrade)?.symbol ?? "-"
            parts.append(String(localized: .gradesReplacedBy(first, other.title)))
        } else if let original = c.retakeOf.flatMap({ id in listed.first { $0.id == id } }) {
            parts.append(String(localized: .gradesRetakeOf(original.title)))
        } else if let plan = c.retake {
            parts.append(String(localized: .gradesRetakePlanned(GradeOutlookModel.term(plan.year, plan.term))))
        }
        return parts.joined(separator: ", ")
    }

    func countsInGpa(_ c: Course) -> Bool { standings[c.id] == nil && catalog.grade(c.finalGrade)?.countsInGpa == true }

    func toggle(_ semester: UUID) { expanded = expanded == semester ? nil : semester }

    // MARK: Simulation

    var currentMembers: [Course] {
        workspace.currentSemester.map { s in listed.filter { $0.semesterId == s.id }.sorted { $0.title < $1.title } } ?? []
    }

    // 가정 성적은 과목에 저장한다. 다른 기기와 CLI의 평점도 같은 가정으로 계산되고, 확정 성적과 섞이지 않는다.
    func pick(_ course: Course) -> UUID? { course.finalGrade ?? course.expectedGrade }

    // 성적이 나온 과목은 가정할 것이 없다.
    func isConfirmed(_ course: Course) -> Bool { course.finalGrade != nil }

    func setPick(_ grade: UUID?, for course: Course) {
        guard course.finalGrade == nil, grade != course.expectedGrade else { return }
        workspace.run(CourseSet(course: course.id, [.expectedGrade(grade)]))
    }

    var hasPicks: Bool { currentMembers.contains { $0.finalGrade == nil && $0.expectedGrade != nil } }

    func resetPicks() { if let s = workspace.currentSemester { workspace.run(CourseExpectedReset(semester: s.id)) } }

    // 재수강 과목은 상한을 넘는 평어를 내놓지 않는다.
    func gradeOptions(_ course: Course) -> [LetterGrade] { catalog.grades(for: course, retake: workspace.transcript.retake) }

    func confirmedGrade(_ course: Course) -> String {
        String(localized: .gradesSimulationConfirmed(catalog.grade(course.finalGrade)?.symbol ?? "-"))
    }

    func courseDetail(_ c: Course) -> String {
        String(localized: .gradesSimulationCourseDetail(c.credits.formatted(), c.gradingMode.label))
    }

    var simulatedTerm: GPACalculator.Summary? {
        workspace.currentSemester.map { GPACalculator.semester($0, courses: expectedCourses, catalog: catalog) }
    }

    var simulatedTermDetail: String? {
        simulatedTerm.map {
            $0.effectiveCredits > 0
                ? String(localized: .gradesEffectiveCredits($0.effectiveCredits.formatted()))
                : String(localized: .gradesSimulationPickToCompute)
        }
    }

    var simulatedTotal: GPACalculator.Summary {
        GPACalculator.cumulative(semesters: semesters, courses: expectedCourses, catalog: catalog)
    }

    var simulatedPercentile: String? {
        simulatedTerm?.gpa.map { PercentileRule.label(workspace.transcript.percentile.percentile(gpa: $0)) }
    }

    var simulatedChange: Double? {
        guard let now = cumulative.gpa, let then = simulatedTotal.gpa, abs(then - now) >= 0.0005 else { return nil }
        return then - now
    }

    // MARK: Trend

    var points: [Point] {
        let recorded = Self.points(GPACalculator.trend(semesters: semesters, courses: courses, catalog: catalog))
        let expected = expectedCourses
        guard expected != courses else { return recorded }
        let known = Dictionary(keepingFirst: recorded.map { ($0.id, $0.gpa) })
        return Self.points(GPACalculator.trend(semesters: semesters, courses: expected, catalog: catalog)).map { p in
            var p = p
            p.simulated = known[p.id].map { abs($0 - p.gpa) >= 0.0005 } ?? true
            return p
        }
    }

    static func points(_ trend: [GPATrendPoint]) -> [Point] {
        trend.flatMap { t in
            let label = t.semester.shortTitle
            return [Point(label: label, series: .semester, gpa: t.gpa, credits: t.credits)]
                + (t.cumulative.map { [Point(label: label, series: .cumulative, gpa: $0)] } ?? [])
        }
    }

    static func floor(_ points: [Point]) -> Double { max(0, ((points.map(\.gpa).min() ?? 3.5) * 2).rounded(.down) / 2 - 0.5) }

    // 평어표의 평점이 매우 크면 0.5 간격의 눈금이 수백만 개가 되고, 평점이 모두 음수이면 바닥이 꼭대기보다 높아 범위가 거꾸로 된다.
    static func axis(from low: Double, to top: Double) -> (domain: ClosedRange<Double>, ticks: [Double]) {
        let low = low.isFinite ? low : 0
        let top = top.isFinite ? max(top, low + 0.5) : low + 0.5
        var step = 0.5
        while (top - low) / step > 10 { step *= 2 }
        return (low...top, Array(stride(from: low, through: top, by: step)))
    }

    static func dashed(_ cumulative: [Point]) -> [Point] {
        cumulative.firstIndex(where: \.simulated).map { Array(cumulative[max(0, $0 - 1)...]) } ?? []
    }

    static func legendValue(_ points: [Point], series: Series, at label: String?) -> String {
        guard let p = points.first(where: { $0.label == label && $0.series == series }) else { return "" }
        return [
            GPACalculator.label(p.gpa) + (p.credits > 0 ? ", " + credits(p.credits) : ""),
            p.simulated ? String(localized: .gradesTrendExpected) : nil,
        ]
        .compactMap { $0 }.joined(separator: " ")
    }

    static func gpa(_ s: GPACalculator.Summary) -> String { GPACalculator.label(s.gpa) }

    static func credits(_ n: Double) -> String { String(localized: .gradesCredits(n.formatted())) }
}

extension Semester {
    var shortTitle: String { title.replacingOccurrences(of: "학기", with: "") }
}
