import FolioCore
import Foundation

// 계획 화면의 기간 블록이 그리는 값이다. 시험마다 한 줄이고 하루가 한 칸이며, 칸은 그날 한 만큼 찬다.
public struct PlanTimeline: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        // 기간 밖이고 놓인 항목도 없는 날이다.
        case off
        case study, mock, exam
    }

    public struct Cell: Sendable, Equatable, Identifiable {
        public var day: LocalDate
        public var kind: Kind
        // 그날 몫 가운데 그날 한 몫이다. 0과 1 사이다.
        public var fraction: Double
        public var id: LocalDate { day }

        public init(day: LocalDate, kind: Kind, fraction: Double = 0) {
            self.day = day
            self.kind = kind
            self.fraction = fraction
        }
    }

    public struct Lane: Sendable, Equatable, Identifiable {
        public var courseId: UUID
        public var examId: UUID
        public var examTitle: String
        public var examDay: LocalDate
        public var examStart: Date?
        public var examEnd: Date?
        public var period: ExamPlanPeriod
        // 모든 단계를 끝낸 정리 노트와 계획에 든 정리 노트의 수다.
        public var notes: PlanProgress
        // 판의 날마다 한 칸이다.
        public var cells: [Cell]
        public var id: UUID { examId }
    }

    public var days: [LocalDate]
    public var lanes: [Lane]

    public init(days: [LocalDate] = [], lanes: [Lane] = []) {
        self.days = days
        self.lanes = lanes
    }

    public var isEmpty: Bool { lanes.isEmpty }

    // 과목들의 시험을 한 판으로 모은다. 가까운 시험이 위에 오고, 판은 가장 이른 기간의 첫날부터 마지막 시험 날까지다.
    public init(_ courses: [CourseStudy], now: Date, settings: Settings, calendar: Calendar) {
        let loads = courses.flatMap { study in
            study.plannedExams(now: now, calendar: calendar).compactMap { study.load(of: $0, settings: settings, calendar: calendar) }
        }
        .enumerated().sorted { ($0.element.examDay, $0.offset) < ($1.element.examDay, $1.offset) }.map(\.element)
        guard let first = loads.map(\.first).min(), let last = loads.map(\.examDay).max() else {
            self.init()
            return
        }
        let days = (0...max(first.days(until: last), 0)).map { first.adding(days: $0) }
        self.init(days: days, lanes: loads.map { $0.lane(days) })
    }
}

// 시험 하나의 날마다의 몫이다. 항목 하나가 1이고, 하다 만 항목은 한 만큼만 센다. 카드 30장의 정독이 문제 5개의 문제풀이를
// 여섯 배로 누르지 않도록 낱개 수가 아니라 항목의 몫으로 더한다.
private struct PlanLoad {
    var courseId: UUID
    var exam: Exam
    var examDay: LocalDate
    var period: ExamPlanPeriod
    var notes: PlanProgress
    // 그날 한 몫이다.
    var did: [LocalDate: Double] = [:]
    // 그날에 놓였던 항목이 그날이 끝날 때 남긴 몫이다.
    var left: [LocalDate: Double] = [:]
    var placed: Set<LocalDate> = []
    var mocks: Set<LocalDate> = []

    // 기간을 뒤로 고쳐도 그 전에 끝낸 항목은 제날에 남으므로, 그 날부터 그린다.
    var first: LocalDate { ([period.start] + placed + did.keys).min() ?? period.start }

    func lane(_ days: [LocalDate]) -> PlanTimeline.Lane {
        PlanTimeline.Lane(
            courseId: courseId, examId: exam.id, examTitle: exam.title, examDay: examDay, examStart: exam.start, examEnd: exam.end,
            period: period, notes: notes, cells: days.map(cell))
    }

    func cell(_ day: LocalDate) -> PlanTimeline.Cell {
        if day == examDay { return PlanTimeline.Cell(day: day, kind: .exam) }
        let (did, left) = (did[day] ?? 0, left[day] ?? 0)
        let inPeriod = period.start <= day && day <= period.end
        guard mocks.contains(day) || inPeriod || placed.contains(day) || did > 0 else { return PlanTimeline.Cell(day: day, kind: .off) }
        // 그날 항목을 앞선 날에 모두 끝냈으면 그날은 남은 것이 없는 날이라 다 찬 칸이다.
        let fraction = did + left > 0 ? did / (did + left) : placed.contains(day) ? 1 : 0
        return PlanTimeline.Cell(day: day, kind: mocks.contains(day) ? .mock : .study, fraction: fraction)
    }
}

extension CourseStudy {
    // 칸의 전체는 그날에 놓였던 항목의 몫이다. 미룬 항목은 미루기 전의 날에도 놓였던 것으로 세어, 6할을 하고 미룬 날의 칸이 6할
    // 찬다. 미룬 날이 아무것도 안 한 날로 보이지 않게 하려는 것이다(#573). 못 하고 지난 항목은 오늘의 줄에 얹히므로 오늘의 몫에도
    // 든다. 다른 날에 놓인 항목을 한 양은 한 날의 칸에 더해지고, 칸은 다 차면 더 차지 않는다.
    fileprivate func load(of exam: Exam, settings: Settings, calendar: Calendar) -> PlanLoad? {
        guard let start = exam.start, let period = exam.planPeriod else { return nil }
        var load = PlanLoad(
            courseId: file.course.id, exam: exam, examDay: settings.studyDay(of: start, calendar: calendar), period: period,
            notes: PlanProgress(done: 0, total: 0))
        var open: [UUID: Bool] = [:]
        for item in exam.plan where !item.isRemoved {
            let daily = daily(of: item)
            let total = Double(daily.total)
            let done = daily.days.values.reduce(0, +) >= daily.total
            for (day, amount) in daily.days { load.did[day, default: 0] += Double(amount) / total }
            for home in Set([item.day, item.shownDay(today: today, done: done)] + [item.postponedFrom].compactMap { $0 }) {
                let through = daily.days.filter { $0.key <= home }.values.reduce(0, +)
                load.left[home, default: 0] += Double(daily.total - through) / total
                load.placed.insert(home)
            }
            if item.target.kind == .mock { load.mocks.insert(item.day) }
            if item.target.kind == .note, let note = item.target.id { open[note] = (open[note] ?? false) || !done }
        }
        load.notes = PlanProgress(done: open.values.count { !$0 }, total: open.count)
        return load
    }
}
