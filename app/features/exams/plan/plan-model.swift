import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Observation
import SwiftUI

@MainActor @Observable
final class PlanModel {
    // 오늘 화면은 이번 학기 과목의 오늘 줄을, 계획 화면은 이번 학기 과목의 계획 전체를, 과목의 공부 탭은 그 과목의 계획을, 시험 화면은
    // 시험 하나의 계획을 보인다.
    enum Scope: Equatable {
        case today
        case term
        case course(UUID)
        case exam(course: UUID, exam: UUID)
    }

    struct Period: Identifiable {
        var courseId: UUID
        var exam: Exam
        var title: String
        // 계획 화면에서는 과목 이름이 제목이고 시험이 둘째 줄이다.
        var detail: String?
        var period: ExamPlanPeriod
        var start: Date
        var end: Date
        var id: UUID { exam.id }
    }

    // 타임라인 머리의 한 칸이다. 달은 첫 칸과 1일에만 적는다.
    struct DayLabel: Identifiable {
        var day: LocalDate
        var number: String
        var weekday: String
        var month: String?
        var isToday: Bool
        var id: LocalDate { day }
    }

    let workspace: Workspace
    let scope: Scope
    var pending: PendingAction?
    var joining: PlanJoinModel?
    var renaming: PlanRenameModel?
    var showsAll = false
    var editsPeriods = false
    var newTitle = ""
    var newDay = Date.now
    // 모의고사의 문제 순서를 정하는 씨앗이다. 다시 그려도 같은 순서로 연다.
    private let seed = UInt64.random(in: 1...UInt64.max)

    init(workspace: Workspace, scope: Scope) {
        self.workspace = workspace
        self.scope = scope
        newDay = workspace.today.date(in: workspace.calendar) ?? workspace.now
    }

    var today: LocalDate { workspace.today }

    // MARK: The board

    var board: PlanBoard {
        switch scope {
        case .today, .term: return workspace.planBoard(workspace.currentCourses)
        case .course(let id): return workspace.course(id).map { workspace.planBoard([$0]) } ?? PlanBoard()
        case .exam(let course, let id):
            guard let study = workspace.study(of: course), let exam = study.file.exams.first(where: { $0.id == id }) else {
                return PlanBoard()
            }
            // 어제 오답은 시험이 아니라 과목의 줄이라 시험 하나의 계획에는 두지 않는다.
            var board = study.planBoard([exam])
            board.today.removeAll { $0.examId == nil }
            return board
        }
    }

    var showsCourse: Bool { scope == .today || scope == .term }
    // 오늘 화면은 오늘의 줄만 카드로 보이고, 그 밖의 곳은 오늘과 다음 날들을 레일 그래프 하나로 보인다.
    var showsNext: Bool { scope != .today }
    var showsTimeline: Bool { scope == .term }
    var addsTasks: Bool { if case .exam = scope { true } else { false } }
    // 계획 화면과 과목의 공부 탭에서는 블록들이 페이지의 블록 간격으로 선다. 시험 카드 아래와 오늘 화면에서는 한 묶음으로 붙는다.
    var fillsPage: Bool {
        switch scope {
        case .term, .course: true
        case .today, .exam: false
        }
    }

    func shows(_ board: PlanBoard, _ periods: [Period]) -> Bool {
        addsTasks || !periods.isEmpty || !board.today.isEmpty || (showsNext && !board.next.isEmpty)
    }

    func todayNote(_ board: PlanBoard) -> String {
        var parts = [dayLabel(today)]
        if board.notes > 0 { parts.append(String(localized: .planNoteNotes(board.notes))) }
        if board.wrong > 0 { parts.append(String(localized: .planNoteWrong(board.wrong))) }
        if board.late > 0 { parts.append(String(localized: .planNoteLate(board.late))) }
        return parts.joined(separator: ", ")
    }

    // 접혀 있으면 설정한 날 수까지만 낸다.
    func days(_ board: PlanBoard) -> (shown: [PlanBoard.Day], folded: Int) {
        let limit = max(workspace.settings.study.planShownDays, 1)
        let shown = showsAll ? board.next : Array(board.next.prefix(limit))
        return (shown, board.next.count - min(board.next.count, limit))
    }

    func dayLabel(_ day: LocalDate) -> String {
        day.date(in: workspace.calendar).map { CourseFile.day($0, calendar: workspace.calendar) } ?? day.description
    }

    // MARK: A row

    func accent(_ row: PlanRow) -> CourseAccent { workspace.accent(row.courseId) }

    func detail(_ row: PlanRow) -> String {
        var parts: [String] = row.topic.map { [$0] } ?? []
        if showsCourse, let course = workspace.course(row.courseId) { parts.append(course.title) }
        if let subject = row.subject { parts.append(String(localized: .planUnit(subject))) }
        // 어제 오답은 다시 맞힌 만큼을 적는다. 줄에 단계 칩이 없어 진행을 보일 자리가 여기뿐이다.
        if case .wrong(let progress) = row.kind, progress.isStarted {
            parts.append(String(localized: .planWrongFixed(progress.total, progress.done)))
        }
        if namesExam(row), let exam = exam(of: row) { parts.append(exam.title) }
        if let from = row.lateFrom { parts.append(String(localized: .planFrom(dayLabel(from)))) }
        return parts.joined(separator: ", ")
    }

    // 계획이 있는 시험이 둘 이상인 과목의 줄은 어느 시험의 것인지 적는다.
    private func namesExam(_ row: PlanRow) -> Bool {
        switch scope {
        case .term, .course: plannedExams(in: row.courseId).count > 1
        case .today, .exam: false
        }
    }

    func badge(_ row: PlanRow) -> (text: String, tone: Tone)? {
        switch row.kind {
        // 모두 다시 맞힌 줄은 끝낸 줄이라 꼬리표를 떼고, 한 만큼은 둘째 줄이 말한다.
        case .wrong(let progress): progress.isDone ? nil : (String(localized: .planNoteWrong(progress.left)), .danger)
        case .makeNote where !row.isDone: (String(localized: .planNoNote), .warning)
        case .makeNote, .note, .joined, .mock, .custom: nil
        }
    }

    // 한 줄짜리 행의 끝에 두는 말 하나다. 고칠 일이 먼저이고, 없으면 끝낸 단계의 수다.
    func status(_ row: PlanRow) -> (text: String, tone: Tone)? {
        if row.isLate { return (String(localized: .planLate), .warning) }
        if let badge = badge(row) { return badge }
        let steps = steps(row)
        guard steps.count > 1 else { return nil }
        return ("\(row.doneSteps)/\(steps.count)", .plain)
    }

    // 단계가 없는 줄(모의고사, 직접 쓴 할 일, 끝낸 노트 만들기)의 칩에 쓰는 이름이다.
    func label(_ step: PlanRow.Step, in row: PlanRow) -> String {
        // 여러 노트를 묶은 줄의 단계는 어느 노트의 것인지 앞에 적는다("08 문제풀이").
        if let label = step.label, let name = step.name { return String(localized: .planStepNamed(name, label)) }
        if let label = step.label { return label }
        return switch row.kind {
        case .mock: String(localized: .planStepMock)
        case .makeNote: String(localized: .planStepMakeNote)
        case .custom, .note, .joined, .wrong: String(localized: .menuDone)
        }
    }

    // 하다 만 단계의 칩은 한 양과 전체 양을 이름 뒤에 적는다.
    func chip(_ step: PlanRow.Step, in row: PlanRow) -> String {
        let name = label(step, in: row)
        guard step.progress.isStarted, !step.isDone else { return name }
        return String(localized: .planStepProgress(name, step.progress.done, step.progress.total))
    }

    // 노트 만들기는 경고 꼬리표가 그 자리를 맡으므로, 끝낸 뒤에만 칩을 보인다.
    func steps(_ row: PlanRow) -> [PlanRow.Step] {
        if case .makeNote = row.kind, !row.isDone { return [] }
        return row.shownSteps
    }

    private func study(_ row: PlanRow) -> CourseStudy? { workspace.study(of: row.courseId) }

    private func exam(of row: PlanRow) -> Exam? { workspace.course(row.courseId)?.file.exams.first { $0.id == row.examId } }

    private func plannedExams(in course: UUID) -> [Exam] {
        workspace.study(of: course)?.plannedExams(now: workspace.now, calendar: workspace.calendar) ?? []
    }

    // 줄이나 단계를 누르면 여는 곳이다. 정독은 노트를 열고 그 옆 칸에 노트의 카드를 연다. 모의고사와 어제 오답은 풀기를 열고,
    // 직접 쓴 할 일은 열 곳이 없다.
    enum Destination {
        case link(AppLink, beside: AppLink? = nil)
        case solve(SolveRequest)
    }

    func destination(_ row: PlanRow, step: PlanRow.Step?) -> Destination? {
        let link = step.map(row.link(for:)) ?? row.link(for: nil)
        if let link { return .link(link, beside: step.map(row.companion(for:)) ?? row.companion(for: nil)) }
        guard let solve = study(row)?.solve(row, seed: seed) else { return nil }
        return .solve(SolveRequest(plan: solve, course: row.courseId, item: row.open.first))
    }

    // MARK: Changing a row

    func setDone(_ items: [UUID], _ done: Bool, in row: PlanRow) {
        workspace.setPlanItems(items, done: done, course: row.courseId)
    }

    // 직접 쓴 할 일의 칩은 열 곳이 없어 누르면 바로 체크한다.
    func toggle(_ step: PlanRow.Step, in row: PlanRow) { setDone([step.item], !step.isDone, in: row) }

    private func postponing(_ row: PlanRow) -> ExamPlanPostpone? {
        row.examId.map { ExamPlanPostpone(course: row.courseId, exam: $0, items: row.open) }
    }

    func canPostpone(_ row: PlanRow) -> Bool { postponing(row).map(workspace.can) ?? false }

    func postpone(_ row: PlanRow) { if let action = postponing(row) { workspace.run(action) } }

    // 미루면 가는 날이 내일인지에 따라 메뉴의 이름이 달라진다.
    func postponesToTomorrow(_ row: PlanRow) -> Bool { row.day <= today }

    func advance(_ row: PlanRow) {
        guard let exam = row.examId else { return }
        workspace.run(ExamPlanAdvance(course: row.courseId, exam: exam, items: row.open))
    }

    // 날짜 고르기가 내놓는 날이다. 옮길 수 있는 날에서 그 줄이 지금 있는 날을 뺀다.
    func moveDays(_ row: PlanRow) -> [LocalDate] {
        guard let exam = exam(of: row), let study = study(row) else { return [] }
        return study.planDays(of: exam, settings: workspace.settings, calendar: workspace.calendar).prefix(Self.moveDayLimit)
            .filter { $0 != row.day }
    }

    // 메뉴가 화면보다 길어지지 않게 하는 수다. 더 먼 날은 기간을 고쳐서 옮긴다.
    static let moveDayLimit = 21

    func move(_ row: PlanRow, to day: LocalDate) {
        guard let exam = row.examId else { return }
        workspace.run(ExamPlanMove(course: row.courseId, exam: exam, items: row.open, day: day))
    }

    func remove(_ row: PlanRow) {
        guard let exam = row.examId else { return }
        pending = workspace.ask(ExamPlanRemove(course: row.courseId, exam: exam, items: row.steps.map(\.item)))
    }

    // 묶을 다른 문제풀이가 없으면 메뉴의 행을 끈다.
    func canJoin(_ row: PlanRow) -> Bool { (exam(of: row).flatMap { study(row)?.joinable(row, in: $0) } ?? []).count > 1 }

    func join(_ row: PlanRow) { joining = PlanJoinModel(workspace: workspace, row: row) }

    func rename(_ row: PlanRow) { renaming = PlanRenameModel(workspace: workspace, row: row) }

    func split(_ row: PlanRow) {
        guard let exam = row.examId, let item = row.steps.first?.item else { return }
        workspace.run(ExamPlanSplit(course: row.courseId, exam: exam, item: item))
    }

    // MARK: The graph

    private var graphCourses: [LoadedCourse] {
        switch scope {
        case .today, .term: workspace.currentCourses
        case .course(let id), .exam(let id, _): workspace.course(id).map { [$0] } ?? []
        }
    }

    // 접혀 있으면 보이는 마지막 날까지만 그려, 레일이 그 날에서 끝난다.
    func graph(_ board: PlanBoard) -> PlanGraph {
        var board = board
        let days = days(board)
        board.next = days.shown
        let lanes = workspace.planTimeline(graphCourses).lanes.filter { lane in
            if case .exam(_, let only) = scope { lane.examId == only } else { true }
        }
        let through = days.folded > 0 && !showsAll ? board.next.last?.day ?? today : nil
        let exams = lanes.map {
            PlanGraph.ExamDay(
                courseId: $0.courseId, examId: $0.examId, title: $0.examTitle, day: $0.examDay, start: $0.examStart, end: $0.examEnd)
        }
        .filter { exam in through.map { exam.day <= $0 } ?? true }
        // 레일은 사이드바의 과목 차례로 선다. 과목의 차례를 두 곳에서 따로 정하지 않으려는 것이다.
        let courses = workspace.currentSemester.map { workspace.sidebarCourses(in: $0).map(\.id) } ?? []
        return PlanGraph(board: board, today: today, courses: courses, exams: exams)
    }

    func accent(_ course: UUID) -> CourseAccent { workspace.accent(course) }

    func railTitle(_ course: UUID) -> String { workspace.course(course)?.title ?? "" }

    // 레일의 색이다. 한 줄로 접은 그래프의 레일은 과목을 가리키지 않아 회색이다.
    func railColors(_ graph: PlanGraph, count: Int) -> [Color] {
        (0..<count).map { graph.lanes.indices.contains($0) ? accent(graph.lanes[$0]).color : Theme.Palette.lineStrong }
    }

    func graphDay(_ day: LocalDate) -> String { day == today ? String(localized: .planGraphToday(dayLabel(day))) : dayLabel(day) }

    // 마디가 찬 정도다. 줄의 단계가 한 만큼의 평균이다.
    func fraction(_ row: PlanRow) -> Double {
        if case .wrong(let progress) = row.kind { return progress.fraction }
        let steps = row.shownSteps
        return steps.isEmpty ? 0 : steps.map(\.progress.fraction).reduce(0, +) / Double(steps.count)
    }

    func spoken(_ row: PlanRow) -> String { String(localized: .planGraphSpoken(row.title, Int((fraction(row) * 100).rounded()))) }

    func examLabel(_ exam: PlanGraph.ExamDay) -> String {
        showsCourse ? workspace.course(exam.courseId).map { "\($0.title) \(exam.title)" } ?? exam.title : exam.title
    }

    // 시각 없이 만든 시험은 자정에 놓이므로 시각을 쓰지 않는다.
    func examTime(_ exam: PlanGraph.ExamDay) -> String? {
        guard let start = exam.start, DateTimeText.hasTime(start, calendar: workspace.calendar) else { return nil }
        return DateTimeText.clock(start, calendar: workspace.calendar)
    }

    // 같은 날 앞선 시험이 끝난 뒤부터 이 시험까지 비는 시간이다.
    func examFree(_ exam: PlanGraph.ExamDay) -> String? {
        guard let from = exam.freeFrom, let minutes = exam.freeMinutes, examTime(exam) != nil else { return nil }
        let length =
            switch (minutes / 60, minutes % 60) {
            case (0, let m): String(localized: .planGraphFreeMinutes(m))
            case (let h, 0): String(localized: .planGraphFreeHours(h))
            case (let h, let m): String(localized: .planGraphFreeHoursMinutes(h, m))
            }
        return String(localized: .planGraphExamFree(DateTimeText.clock(from, calendar: workspace.calendar), length))
    }

    // MARK: Ordering a row

    private func place(_ row: PlanRow, at slot: (day: LocalDate, order: Double)?) {
        guard let exam = row.examId, let slot else { return }
        workspace.run(
            ExamPlanOrder(course: row.courseId, exam: exam, items: row.steps.map(\.item), position: slot.order, day: slot.day))
    }

    func canMove(_ row: PlanRow, up: Bool) -> Bool { graph(board).slot(moving: row, up: up) != nil }

    func move(_ row: PlanRow, up: Bool) { place(row, at: graph(board).slot(moving: row, up: up)) }

    // 끌어 놓은 줄은 위에서 왔으면 놓인 줄의 뒤에, 아래에서 왔으면 앞에 선다. 목록에서 줄을 끌어 옮길 때와 같다.
    func drop(_ id: String, on target: PlanRow) -> Bool {
        let graph = graph(board)
        guard let from = graph.lines.firstIndex(where: { $0.id == id }), let to = graph.lines.firstIndex(where: { $0.id == target.id }),
            case .row(let row) = graph.lines[from].mark, let slot = graph.slot(moving: row, beside: target, after: from < to)
        else { return false }
        place(row, at: slot)
        return true
    }

    func merge(_ row: PlanRow) {
        guard let exam = row.examId else { return }
        workspace.run(ExamPlanMerge(course: row.courseId, exam: exam, items: row.steps.map(\.item) + row.apart))
    }

    func detach(_ step: PlanRow.Step, from row: PlanRow) {
        guard let exam = row.examId else { return }
        workspace.run(ExamPlanDetach(course: row.courseId, exam: exam, items: [step.item]))
    }

    // MARK: Periods

    var periods: [Period] {
        let courses: [UUID]
        switch scope {
        case .today: return []
        case .term: courses = workspace.currentCourses.map(\.id)
        case .course(let id): courses = [id]
        case .exam(let course, _): courses = [course]
        }
        let periods = courses.flatMap { course in
            plannedExams(in: course).compactMap { exam -> Period? in
                if case .exam(_, let only) = scope, only != exam.id { return nil }
                guard let period = exam.planPeriod, let start = period.start.date(in: workspace.calendar),
                    let end = period.end.date(in: workspace.calendar)
                else { return nil }
                let name = String(localized: .planPeriodExam(exam.title, examDay(exam)))
                let title = showsCourse ? workspace.course(course)?.title ?? name : name
                return Period(
                    courseId: course, exam: exam, title: title, detail: showsCourse ? name : nil, period: period, start: start, end: end)
            }
        }
        guard scope == .term else { return periods }
        // 타임라인의 줄과 같은 차례다. 가까운 시험이 위에 온다.
        return periods.enumerated().sorted { a, b in
            (a.element.exam.start ?? .distantFuture, a.offset) < (b.element.exam.start ?? .distantFuture, b.offset)
        }
        .map(\.element)
    }

    private func examDay(_ exam: Exam) -> String { exam.start.map { CourseFile.day($0, calendar: workspace.calendar) } ?? "" }

    func periodNote(_ periods: [Period]) -> String {
        guard let first = periods.map(\.period.start).min(), let last = periods.map(\.period.end).max() else { return "" }
        return dayLabel(first) + " – " + dayLabel(last)
    }

    func setStart(_ date: Date, of period: Period) {
        workspace.run(ExamPlanMake(course: period.courseId, exam: period.exam.id, start: LocalDate(date, in: workspace.calendar)))
    }

    func setEnd(_ date: Date, of period: Period) {
        workspace.run(ExamPlanMake(course: period.courseId, exam: period.exam.id, end: LocalDate(date, in: workspace.calendar)))
    }

    func setAfter(_ after: ExamPlanPeriod.After, of period: Period) {
        workspace.run(ExamPlanMake(course: period.courseId, exam: period.exam.id, after: after))
    }

    var afterOptions: [(ExamPlanPeriod.After, String)] {
        [(.empty, String(localized: .planAfterEmpty)), (.mock, String(localized: .planAfterMock))]
    }

    // MARK: The timeline

    var timeline: PlanTimeline { showsTimeline ? workspace.planTimeline(workspace.currentCourses) : PlanTimeline() }

    // 계획 화면의 머리 아래 한 줄이다. "시험 4 · 오늘 노트 3 · 밀림 1"
    func summary(_ board: PlanBoard, _ timeline: PlanTimeline) -> String? {
        guard !timeline.isEmpty else { return nil }
        var parts = [String(localized: .planSummaryExams(timeline.lanes.count))]
        if board.notes > 0 { parts.append(String(localized: .planSummaryTodayNotes(board.notes))) }
        if board.wrong > 0 { parts.append(String(localized: .planNoteWrong(board.wrong))) }
        if board.late > 0 { parts.append(String(localized: .planNoteLate(board.late))) }
        return parts.joined(separator: ", ")
    }

    func timelineNote(_ timeline: PlanTimeline) -> String {
        guard let first = timeline.days.first, let last = timeline.days.last else { return "" }
        return dayLabel(first) + " – " + dayLabel(last)
    }

    func dayLabels(_ timeline: PlanTimeline) -> [DayLabel] {
        timeline.days.enumerated().map { i, day in
            let weekday = day.date(in: workspace.calendar).map { WeekdayLetters.letter(workspace.calendar.isoWeekday(of: $0)) } ?? ""
            return DayLabel(
                day: day, number: "\(day.day)", weekday: weekday,
                month: i == 0 || day.day == 1 ? String(localized: .planTimelineMonth(day.month)) : nil, isToday: day == today)
        }
    }

    // 타임라인을 처음 열 때 맨 왼쪽에 두는 날이다. 어제 한 만큼이 함께 보이도록 오늘의 하루 앞이다.
    func timelineStart(_ timeline: PlanTimeline) -> LocalDate? {
        guard let first = timeline.days.first, let last = timeline.days.last else { return nil }
        return min(max(today.adding(days: -1), first), last)
    }

    func laneTitle(_ lane: PlanTimeline.Lane) -> String { workspace.course(lane.courseId)?.title ?? lane.examTitle }

    // "기말고사 12/14(월) · 노트 3/6"
    func laneDetail(_ lane: PlanTimeline.Lane) -> String {
        var parts = [String(localized: .planPeriodExam(lane.examTitle, dayLabel(lane.examDay)))]
        if lane.notes.total > 0 { parts.append(String(localized: .planLaneNotes(lane.notes.done, lane.notes.total))) }
        return parts.joined(separator: ", ")
    }

    func laneAccent(_ lane: PlanTimeline.Lane) -> CourseAccent { workspace.accent(lane.courseId) }

    // 화면 낭독이 줄 하나를 한 문장으로 읽는다. 칸마다 읽으면 하루가 스무 번 넘게 멈춘다.
    func laneSpoken(_ lane: PlanTimeline.Lane) -> String {
        String(
            localized: .planLaneSpoken(laneTitle(lane), laneDetail(lane), dayLabel(lane.period.start), dayLabel(lane.period.end)))
    }

    // MARK: Written tasks

    private var adding: ExamPlanAdd? {
        guard case .exam(let course, let exam) = scope else { return nil }
        return ExamPlanAdd(
            course: course, exam: exam, title: newTitle.trimmingCharacters(in: .whitespaces), day: LocalDate(newDay, in: workspace.calendar)
        )
    }

    var canAdd: Bool { adding.map(workspace.can) ?? false }

    // 직접 놓을 수 있는 단계 하나다. 시험의 정리 노트마다 세 단계다.
    struct StageOption: Identifiable {
        var note: UUID
        var stage: PlanStage
        var title: String
        var id: String { "\(note)-\(stage.rawValue)" }
    }

    var stageOptions: [StageOption] {
        guard case .exam(let course, let id) = scope, let file = workspace.course(course)?.file,
            let exam = file.exams.first(where: { $0.id == id })
        else { return [] }
        // 증명은 정리류 블록이 있는 노트에만 있는 단계다. 계획을 놓을 때 읽어 둔 값을 쓴다.
        let proofs = Set((exam.planBasis?.notes.notes ?? []).filter(\.proof).map(\.id))
        return file.examNotes(of: exam).flatMap { note in
            PlanStage.stages(proof: proofs.contains(note.id)).map { StageOption(note: note.id, stage: $0, title: note.title) }
        }
    }

    // 날짜 칩에서 고른 날에 놓는다.
    func place(_ option: String) {
        guard case .exam(let course, let exam) = scope, let picked = stageOptions.first(where: { $0.id == option }) else { return }
        workspace.run(
            ExamPlanPlace(
                course: course, exam: exam, note: picked.note, stage: picked.stage, day: LocalDate(newDay, in: workspace.calendar)))
    }

    func add() {
        guard let adding, workspace.run(adding) != nil else { return }
        newTitle = ""
    }
}
