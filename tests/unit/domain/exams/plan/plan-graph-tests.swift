import FolioCore
import FolioDomain
import Foundation
import Testing

struct PlanGraphTests {
    static let a = UUID(), b = UUID()
    static func day(_ d: Int) -> LocalDate {
        guard let day = LocalDate(year: 2026, month: 12, day: d) else { preconditionFailure("12/\(d)") }
        return day
    }

    static func row(_ title: String, _ course: UUID, _ order: Double, on d: Int, wrong: Bool = false) -> PlanRow {
        PlanRow(
            id: title, courseId: course, examId: wrong ? nil : UUID(), kind: wrong ? .wrong(PlanProgress(done: 0, total: 1)) : .custom,
            title: title, subject: nil, day: day(d), lateFrom: nil, steps: [], order: order)
    }

    // 12/8에 a1, b1, a2가 차례로 서고 12/9에 b2가 선다. a의 시험은 12/9, b의 시험은 12/10이다.
    static var graph: PlanGraph {
        let board = PlanBoard(
            today: [row("a1", a, 1, on: 8), row("b1", b, 2, on: 8), row("a2", a, 3, on: 8)],
            next: [.init(day: day(9), rows: [row("b2", b, 1, on: 9)])])
        return PlanGraph(
            board: board, today: day(8), courses: [a, b],
            exams: [
                .init(courseId: a, examId: UUID(), title: "기말", day: day(9)), .init(courseId: b, examId: UUID(), title: "기말", day: day(10)),
                // 지난 시험은 그리지 않는다.
                .init(courseId: a, examId: UUID(), title: "퀴즈", day: day(7)),
            ])
    }

    func titles(_ graph: PlanGraph) -> [String] {
        graph.lines.map { line in
            switch line.mark {
            case .row(let row): row.title
            case .exam(let exam): "시험 \(exam.day.day)"
            case nil: "\(line.day.day)일"
            }
        }
    }

    @Test func daysHoldTheirRowsInOrderAndThenTheExamsOfThatDay() {
        #expect(titles(Self.graph) == ["8일", "a1", "b1", "a2", "9일", "b2", "시험 9", "10일", "시험 10"])
        #expect(Self.graph.lanes == [Self.a, Self.b])
        #expect(Self.graph.lines.map(\.lane) == [0, 0, 1, 0, 0, 1, 0, 0, 1])
    }

    // 12/15에 a의 시험이 13:00~15:00, b의 시험이 20:00이다. b의 줄 둘이 그날에 있다.
    @Test func anExamDayReadsEarlierExamThenTheRowsThenTheirExam() throws {
        let calendar = Calendar(identifier: .gregorian)
        func at(_ hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: hour)))
        }
        let early = UUID(), late = UUID()
        var first = Self.row("b1", Self.b, 1, on: 15), second = Self.row("b2", Self.b, 2, on: 15)
        first.examId = late
        second.examId = late
        let board = PlanBoard(today: [], next: [.init(day: Self.day(15), rows: [first, second])])
        let graph = PlanGraph(
            board: board, today: Self.day(10), courses: [Self.a, Self.b],
            exams: [
                .init(courseId: Self.b, examId: late, title: "저녁", day: Self.day(15), start: try at(20)),
                .init(courseId: Self.a, examId: early, title: "낮", day: Self.day(15), start: try at(13), end: try at(15)),
            ])
        let marks = graph.lines.compactMap { line -> String? in
            switch line.mark {
            case .row(let row): row.title
            case .exam(let exam): exam.title
            case nil: nil
            }
        }
        #expect(marks == ["낮", "b1", "b2", "저녁"])
        // 저녁 시험은 낮 시험이 끝나는 15:00부터 다섯 시간이 빈다. 앞선 시험이 없는 낮 시험은 비는 시간을 적지 않는다.
        let exams = graph.lines.compactMap { line -> PlanGraph.ExamDay? in if case .exam(let e) = line.mark { e } else { nil } }
        #expect(exams.map(\.freeMinutes) == [nil, 300])
        #expect(exams[1].freeFrom == (try at(15)))

        // 낮 시험의 줄이 그날에 있으면 낮 시험은 제 줄 뒤에 서고, 저녁 시험의 줄은 그 뒤다.
        var own = Self.row("a1", Self.a, 3, on: 15)
        own.examId = early
        let mixed = PlanGraph.marks(
            rows: [first, own, second],
            exams: [
                .init(courseId: Self.a, examId: early, title: "낮", day: Self.day(15), start: try at(13)),
                .init(courseId: Self.b, examId: late, title: "저녁", day: Self.day(15), start: try at(20)),
            ])
        let order = mixed.map { mark in
            switch mark {
            case .row(let row): row.title
            case .exam(let exam): exam.title
            }
        }
        #expect(order == ["b1", "a1", "낮", "b2", "저녁"])
    }

    @Test func aRailRunsFromItsFirstMarkToItsLast() {
        let lines = Self.graph.lines
        // a의 레일은 a1에서 시작해 12/9의 시험에서 끝난다. 첫 날짜 머리 위에는 아직 레일이 없다.
        #expect(lines.map { $0.upper[0] } == [false, false, true, true, true, true, true, false, false])
        #expect(lines.map { $0.lower[0] } == [false, true, true, true, true, true, false, false, false])
        // b의 레일은 b1에서 12/10의 시험까지다.
        #expect(lines.map { $0.upper[1] } == [false, false, false, true, true, true, true, true, true])
        #expect(lines.map { $0.lower[1] } == [false, false, true, true, true, true, true, true, false])
    }

    @Test func aCollapsedGraphKeepsTheOrderOnOneRail() {
        let graph = Self.graph.collapsed()
        #expect(titles(graph) == titles(Self.graph) && graph.lanes.isEmpty)
        #expect(graph.lines.allSatisfy { $0.lane == 0 && $0.upper.count == 1 })
        #expect(graph.lines.map { $0.upper[0] } == [false, false, true, true, true, true, true, true, true])
        #expect(graph.lines.last?.lower == [false])
    }

    @Test func railsStandInTheOrderOfTheCoursesGiven() {
        // a의 줄이 먼저 나와도 사이드바에서 b가 앞이면 b의 레일이 왼쪽이다.
        let board = PlanBoard(today: [Self.row("a1", Self.a, 1, on: 8), Self.row("b1", Self.b, 2, on: 8)])
        #expect(PlanGraph(board: board, today: Self.day(8), courses: [Self.b, Self.a], exams: []).lanes == [Self.b, Self.a])
    }

    @Test func aCourseWithoutRowsOrExamsTakesNoRail() {
        let graph = PlanGraph(
            board: PlanBoard(today: [Self.row("b1", Self.b, 1, on: 8)]), today: Self.day(8), courses: [Self.a, Self.b], exams: [])
        #expect(graph.lanes == [Self.b] && !graph.isEmpty)
        #expect(PlanGraph(board: PlanBoard(), today: Self.day(8), courses: [Self.a], exams: []).isEmpty)
    }

    @Test func aRowMovesBetweenItsNewNeighboursEvenOfAnotherCourse() throws {
        let graph = Self.graph
        func row(_ title: String) throws -> PlanRow {
            try #require(graph.lines.compactMap { if case .row(let row) = $0.mark { row } else { nil } }.first { $0.title == title })
        }
        let a1 = try row("a1"), a2 = try row("a2"), b1 = try row("b1"), b2 = try row("b2")
        // a2를 b1의 앞에 놓으면 a1(1)과 b1(2)의 사이다.
        let before = try #require(graph.slot(moving: a2, beside: b1, after: false))
        #expect(before.day == Self.day(8) && before.order == 1.5)
        // 맨 앞과 맨 뒤는 이웃에서 한 걸음 떨어진다.
        #expect(graph.slot(moving: a2, beside: a1, after: false)?.order == 0)
        #expect(graph.slot(moving: a1, beside: a2, after: true)?.order == 4)
        // 다른 날의 줄 곁에 놓으면 그 날로 간다.
        let moved = try #require(graph.slot(moving: a1, beside: b2, after: true))
        #expect(moved.day == Self.day(9) && moved.order == 2)
        #expect(graph.slot(moving: a1, beside: a1, after: true) == nil)

        // 한 줄 위와 아래다. 끝에서는 더 갈 데가 없다.
        #expect(graph.slot(moving: a2, up: true)?.order == 1.5)
        #expect(graph.slot(moving: a1, up: false)?.order == 2.5)
        #expect(graph.slot(moving: a1, up: true) == nil && graph.slot(moving: a2, up: false) == nil)
    }

    @Test func yesterdaysWrongStaysOutOfTheOrder() throws {
        let wrong = Self.row("오답", Self.a, 0, on: 8, wrong: true), a1 = Self.row("a1", Self.a, 1, on: 8),
            a2 = Self.row("a2", Self.a, 2, on: 8)
        let graph = PlanGraph(board: PlanBoard(today: [wrong, a1, a2]), today: Self.day(8), courses: [Self.a], exams: [])
        #expect(graph.slot(moving: a1, up: true) == nil && graph.slot(moving: wrong, up: false) == nil)
        #expect(graph.slot(moving: a2, beside: wrong, after: true) == nil)
        #expect(graph.slot(moving: a2, beside: a1, after: false)?.order == 0)
    }
}
