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

        public init(courseId: UUID, examId: UUID, title: String, day: LocalDate) {
            self.courseId = courseId
            self.examId = examId
            self.title = title
            self.day = day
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

    // `rails`는 사용자가 정한 레일의 차례다. 거기 없는 과목의 레일은 줄이 먼저 나오는 과목부터 왼쪽에 선다. 시험이 가까운 순서로 세우면 며칠 뒤에야 줄이 나오는 과목의 빈 레일이
    // 가운데에 끼었다(사용자, 2026-12-08). 지난 시험 날은 그리지 않는다.
    public init(board: PlanBoard, today: LocalDate, exams: [ExamDay], rails: [UUID] = []) {
        let exams = exams.filter { $0.day >= today }
        var rows: [LocalDate: [PlanRow]] = Dictionary(uniqueKeysWithValues: board.next.map { ($0.day, $0.rows) })
        if !board.today.isEmpty { rows[today] = board.today }
        let days = Set(rows.keys).union(exams.map(\.day)).sorted()
        var lanes: [UUID] = []
        for day in days {
            for course in (rows[day] ?? []).map(\.courseId) + exams.filter({ $0.day == day }).map(\.courseId) where !lanes.contains(course)
            {
                lanes.append(course)
            }
        }
        lanes = SidebarOrder.arrange(lanes, by: rails)
        var lines: [Line] = []
        for day in days {
            lines.append(Line(id: "day-\(day)", day: day, mark: nil, lane: 0, upper: [], lower: []))
            for row in rows[day] ?? [] {
                lines.append(
                    Line(id: row.id, day: day, mark: .row(row), lane: lanes.firstIndex(of: row.courseId) ?? 0, upper: [], lower: []))
            }
            for exam in exams where exam.day == day {
                lines.append(
                    Line(
                        id: "exam-\(exam.examId)", day: day, mark: .exam(exam), lane: lanes.firstIndex(of: exam.courseId) ?? 0, upper: [],
                        lower: []))
            }
        }
        self.lanes = lanes
        self.lines = lines
        connect(rails: lanes.count)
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

    // `course`의 레일을 `target`의 레일 자리로 옮긴 차례다. 왼쪽에서 왔으면 그 오른쪽에, 오른쪽에서 왔으면 그 왼쪽에 선다.
    // `stored`에 든 보이지 않는 과목은 차례를 지킨다.
    public func rails(moving course: UUID, onto target: UUID, stored: [UUID]) -> [UUID]? {
        guard let from = lanes.firstIndex(of: course), let to = lanes.firstIndex(of: target), from != to else { return nil }
        var order = SidebarOrder(courses: stored)
        order.move(lanes, from: from, to: from < to ? to + 1 : to)
        return order.courses
    }

    // 레일을 한 칸 왼쪽이나 오른쪽으로 옮긴 차례다. 더 갈 데가 없으면 nil이다.
    public func rails(moving course: UUID, left: Bool, stored: [UUID]) -> [UUID]? {
        guard let from = lanes.firstIndex(of: course), lanes.indices.contains(left ? from - 1 : from + 1) else { return nil }
        return rails(moving: course, onto: lanes[left ? from - 1 : from + 1], stored: stored)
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
