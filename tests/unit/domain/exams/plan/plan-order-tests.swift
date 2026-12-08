import FolioCore
import Foundation
import PropertyBased
import Testing

@testable import FolioDomain

struct PlanOrderTests {
    @Test func aPlaceBetweenTwoRowsIsTheirMiddleAndAnOpenEndIsOneStepAway() {
        #expect(PlanOrder.between(2, 4) == 3)
        #expect(PlanOrder.between(2, nil) == 3 && PlanOrder.between(nil, 2) == 1 && PlanOrder.between(nil, nil) == 0)
    }

    @Test func rightAfterStaysCloseUnlessARowAlreadyStandsThere() {
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
        #expect(near(PlanOrder.after(5, next: nil), 5.001) && near(PlanOrder.after(5, next: 9), 5.001))
        #expect(near(PlanOrder.after(5, next: 5.001), 5.0005))
        #expect(near(PlanOrder.before(5, previous: nil), 4.999) && near(PlanOrder.before(5, previous: 4.999), 4.9995))
    }

    // 자리는 저절로 받는 수의 크기(천만 단위)에서도 이웃 사이에 든다. 한 줄의 바로 뒤에 열 번을 거듭 끼워 넣어도 차례가 뒤집히지
    // 않는다.
    @Test func aNewPlaceAlwaysFallsStrictlyBetweenItsNeighbours() async {
        await propertyCheck(input: Gen.int(in: -50_000_000...50_000_000), Gen.int(in: 1...1_000_000), Gen.int(in: 1...10)) {
            low, gap, times in
            let a = Double(low) + 0.37, b = a + Double(gap) / 1000
            #expect(a < PlanOrder.between(a, b) && PlanOrder.between(a, b) < b)
            var next: Double? = b
            for _ in 0..<times {
                let placed = PlanOrder.after(a, next: next)
                #expect(a < placed && placed < (next ?? .infinity))
                next = placed
            }
            var previous: Double? = a
            for _ in 0..<times {
                let placed = PlanOrder.before(b, previous: previous)
                #expect((previous ?? -.infinity) < placed && placed < b)
                previous = placed
            }
        }
    }

    @Test func rowsOfSeveralCoursesStandByPlaceWithYesterdaysWrongFirst() {
        guard let day = LocalDate(year: 2026, month: 12, day: 8) else { return }
        func row(_ title: String, _ order: Double, kind: PlanRow.Kind = .custom) -> PlanRow {
            PlanRow(
                id: title, courseId: UUID(), examId: UUID(), kind: kind, title: title, subject: nil, day: day, lateFrom: nil, steps: [],
                order: order)
        }
        let a = PlanBoard(today: [row("a1", 1), row("a3", 3)], next: [.init(day: day.adding(days: 1), rows: [row("a9", 9)])])
        let b = PlanBoard(
            today: [row("오답", 50, kind: .wrong(PlanProgress(done: 0, total: 2))), row("b2", 2)],
            next: [.init(day: day.adding(days: 1), rows: [row("b4", 4)])])
        let merged = PlanBoard.merged([a, b])
        #expect(merged.today.map { $0.title } == ["오답", "a1", "b2", "a3"])
        #expect(merged.next.map { day in day.rows.map { $0.title } } == [["b4", "a9"]])
    }
}
