import FolioCore
import Foundation

// 계획을 레일로 그리는 값이다. 과목마다 곧은 레일 하나가 있고 줄은 제 과목의 레일에 마디로 선다. 위에서 아래가 할 차례다.
// 레일은 그 과목의 첫 마디에서 시작해 마지막 마디(대개 시험)에서 끝난다.
public struct PlanGraph: Sendable, Equatable {
    public struct ExamDay: Sendable, Equatable {
        public var courseId: UUID
        public var examId: UUID
        public var title: String
        public var day: LocalDate
        public var start: Date?
        public var end: Date?
        // 같은 날 앞선 시험이 끝나는 때다. 그때부터 이 시험까지가 이 시험을 공부할 수 있는 시간이다. 앞선 시험이 없으면 nil이다.
        public var freeFrom: Date?

        public init(courseId: UUID, examId: UUID, title: String, day: LocalDate, start: Date? = nil, end: Date? = nil) {
            self.courseId = courseId
            self.examId = examId
            self.title = title
            self.day = day
            self.start = start
            self.end = end
        }

        // 앞선 시험이 끝난 뒤부터 이 시험까지의 분이다.
        public var freeMinutes: Int? {
            guard let freeFrom, let start, start > freeFrom else { return nil }
            return Int(start.timeIntervalSince(freeFrom) / 60)
        }
    }

    public enum Mark: Sendable, Equatable {
        case row(PlanRow)
        case exam(ExamDay)

        public var courseId: UUID {
            switch self {
            case .row(let row): row.courseId
            case .exam(let exam): exam.courseId
            }
        }
    }

    public struct Line: Sendable, Equatable, Identifiable {
        public var id: String
        public var day: LocalDate
        // 날짜 머리는 마디가 없다.
        public var mark: Mark?
        public var lane: Int
        // 레일마다 이 줄의 가운데 위와 아래로 선이 이어지는지다.
        public var upper: [Bool]
        public var lower: [Bool]
    }

    // 레일의 과목이다. 한 줄로 접은 그래프는 레일이 과목을 가리키지 않아 비어 있다.
    public var lanes: [UUID]
    public var lines: [Line]

    public var isEmpty: Bool { !lines.contains { $0.mark != nil } }

    // 레일은 `courses`의 차례로 선다. 사이드바의 과목 차례다. 줄도 시험도 없는 과목은 레일을 받지 않는다. 지난 시험 날은
    // 그리지 않는다.
    public init(board: PlanBoard, today: LocalDate, courses: [UUID], exams: [ExamDay]) {
        let exams = exams.filter { $0.day >= today }
        var rows: [LocalDate: [PlanRow]] = Dictionary(uniqueKeysWithValues: board.next.map { ($0.day, $0.rows) })
        if !board.today.isEmpty { rows[today] = board.today }
        let days = Set(rows.keys).union(exams.map(\.day)).sorted()
        let marked = Set(rows.values.flatMap { $0.map(\.courseId) } + exams.map(\.courseId))
        let lanes = courses.filter(marked.contains) + marked.subtracting(courses).sorted { $0.uuidString < $1.uuidString }
        var lines: [Line] = []
        for day in days {
            lines.append(Line(id: "day-\(day)", day: day, mark: nil, lane: 0, upper: [], lower: []))
            for mark in Self.marks(rows: rows[day] ?? [], exams: exams.filter { $0.day == day }) {
                let id =
                    switch mark {
                    case .row(let row): row.id
                    case .exam(let exam): "exam-\(exam.examId)"
                    }
                lines.append(Line(id: id, day: day, mark: mark, lane: lanes.firstIndex(of: mark.courseId) ?? 0, upper: [], lower: []))
            }
        }
        self.lanes = lanes
        self.lines = lines
        connect(rails: lanes.count)
    }

    // 하루의 줄과 시험을 할 차례로 세운다. 줄은 받은 차례를 지키고, 시험은 시작 시각 순으로 그 시험의 마지막 줄 바로 뒤에 선다.
    // 그날 줄이 없는 시험은 같은 날 더 늦은 시험의 첫 줄 앞이고, 그런 줄도 없으면 맨 뒤다. 낮 시험을 치고 저녁 시험을 공부하는
    // 날에 낮 시험, 공부할 줄, 저녁 시험의 차례로 읽힌다(#702). 시각을 모르는 시험은 받은 차례로 맨 뒤다.
    public static func marks(rows: [PlanRow], exams: [ExamDay]) -> [Mark] {
        var marks = rows.map(Mark.row)
        let timed = exams.enumerated().sorted { a, b in
            (a.element.start ?? .distantFuture, a.offset) < (b.element.start ?? .distantFuture, b.offset)
        }
        .map(\.element)
        func index(of exams: Set<UUID>, last: Bool) -> Int? {
            let holds = { (mark: Mark) in if case .row(let row) = mark { row.examId.map(exams.contains) ?? false } else { false } }
            return last ? marks.lastIndex(where: holds).map { $0 + 1 } : marks.firstIndex(where: holds)
        }
        var floor = 0
        var busyUntil: Date?
        for (i, var exam) in timed.enumerated() {
            if let busyUntil, let start = exam.start, busyUntil <= start { exam.freeFrom = busyUntil }
            let later = Set(timed[(i + 1)...].map(\.examId))
            let wanted = exam.start == nil ? nil : index(of: [exam.examId], last: true) ?? index(of: later, last: false)
            let at = max(floor, wanted ?? marks.count)
            marks.insert(.exam(exam), at: at)
            floor = at + 1
            if let over = exam.end ?? exam.start { busyUntil = max(busyUntil ?? over, over) }
        }
        return marks
    }

    // 좁은 폭에서는 레일을 한 줄로 접는다. 마디는 제 과목의 색을 지키고 차례는 그대로다.
    public func collapsed() -> PlanGraph {
        var graph = self
        graph.lanes = []
        for i in graph.lines.indices { graph.lines[i].lane = 0 }
        graph.connect(rails: 1)
        return graph
    }

    private mutating func connect(rails: Int) {
        var first = [Int?](repeating: nil, count: rails), last = [Int?](repeating: nil, count: rails)
        for (i, line) in lines.enumerated() where line.mark != nil {
            if first[line.lane] == nil { first[line.lane] = i }
            last[line.lane] = i
        }
        for i in lines.indices {
            lines[i].upper = (0..<rails).map { lane in first[lane].map { $0 < i } ?? false && last[lane].map { i <= $0 } ?? false }
            lines[i].lower = (0..<rails).map { lane in first[lane].map { $0 <= i } ?? false && last[lane].map { i < $0 } ?? false }
        }
    }

    // 그 날에 옮길 수 있는 줄이다. 어제 오답은 언제나 맨 앞이라 차례에 들지 않는다.
    private func movable(on day: LocalDate) -> [PlanRow] {
        lines.compactMap { line in
            guard line.day == day, case .row(let row) = line.mark, row.examId != nil else { return nil }
            return row
        }
    }

    // `row`를 `target`의 바로 앞이나 뒤에 놓을 날과 자리다. 자리는 그 날에 선 두 이웃의 사이다. 이웃이 다른 과목의 줄이어도 된다.
    public func slot(moving row: PlanRow, beside target: PlanRow, after: Bool) -> (day: LocalDate, order: Double)? {
        guard row.examId != nil, target.examId != nil, row.id != target.id else { return nil }
        let rows = movable(on: target.day).filter { $0.id != row.id }
        guard let at = rows.firstIndex(where: { $0.id == target.id }) else { return nil }
        let before = after ? rows[at].order : (at > 0 ? rows[at - 1].order : nil)
        let next = after ? (at + 1 < rows.count ? rows[at + 1].order : nil) : rows[at].order
        return (target.day, PlanOrder.between(before, next))
    }

    // 같은 날 안에서 한 줄 위나 아래로 옮길 자리다. 더 갈 데가 없으면 nil이다.
    public func slot(moving row: PlanRow, up: Bool) -> (day: LocalDate, order: Double)? {
        let rows = movable(on: row.day)
        guard let at = rows.firstIndex(where: { $0.id == row.id }) else { return nil }
        let neighbour = up ? at - 1 : at + 1
        guard rows.indices.contains(neighbour) else { return nil }
        return slot(moving: row, beside: rows[neighbour], after: !up)
    }
}
