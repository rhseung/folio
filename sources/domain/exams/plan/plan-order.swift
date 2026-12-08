import FolioCore
import Foundation

// 하루 안에서 계획의 줄이 서는 차례다. 항목마다 수 하나(`ExamPlanItem.order`)를 두고 과목을 넘어 작은 수가 앞에 선다. 차례를
// 과목 밖의 파일에 두지 않으려는 것이다. 줄 하나를 옮길 때 그 항목의 과목 파일만 쓰도록, 새 자리는 이웃한 두 수의 사이다.
public enum PlanOrder {
    static let step = 1.0
    // 다른 과목의 줄이 어디에 있는지 모르는 채로 "바로 뒤"에 놓을 때 띄우는 간격이다. 과목들이 저절로 받는 수는 서로 1 넘게
    // 떨어져 있어 이 간격 안에 다른 과목의 줄이 들지 않는다.
    static let nudge = 0.001

    public static func between(_ before: Double?, _ after: Double?) -> Double {
        switch (before, after) {
        case (let a?, let b?): (a + b) / 2
        case (let a?, nil): a + step
        case (nil, let b?): b - step
        case (nil, nil): 0
        }
    }

    // `next`는 같은 과목에서 그 뒤에 선 줄이다. 바로 뒤에 이미 줄을 끼워 넣었으면 그 사이로 들어간다.
    public static func after(_ anchor: Double, next: Double?) -> Double { min(anchor + nudge, next.map { (anchor + $0) / 2 } ?? .infinity) }

    public static func before(_ anchor: Double, previous: Double?) -> Double {
        max(anchor - nudge, previous.map { (anchor + $0) / 2 } ?? -.infinity)
    }
}

extension CourseStudy {
    // 항목이 하루 안에서 서는 자리다. 사용자가 차례를 정한 적이 없는 항목은 예전 규칙의 차례를 수로 받는다. 종류(정리 노트 만들기,
    // 정리 노트, 모의고사, 직접 쓴 할 일), 가까운 시험, 정리 노트의 차례, 단계 순이다. 끝자리는 시험 날이 같은 두 과목의 항목이
    // 같은 수를 받지 않게 가르는 값이다. 같은 수면 그 사이에 줄을 놓을 수 없다.
    public func planOrders(of exam: Exam) -> [UUID: Double] {
        let position = Dictionary(file.planOrder(of: exam).enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let examDay = exam.planBasis?.examDay
        // 수가 크면 이웃 사이를 거듭 반으로 가를 자리가 줄어들므로 날은 2020년부터 센다.
        let near = examDay.map { Double(($0.year - 2020) * 372 + $0.month * 31 + $0.day) } ?? 0
        let bytes = exam.id.uuid
        let tie = Double(bytes.0) / 1024 + Double(bytes.1) / 262_144
        var orders: [UUID: Double] = [:]
        for (offset, item) in exam.plan.enumerated() {
            if let order = item.order {
                orders[item.id] = order
                continue
            }
            let kind: Double =
                switch item.target.kind {
                case .makeNote: 1
                case .note: 2
                case .mock: 3
                case .custom: 4
                }
            let place = item.target.kind == .note ? item.target.id.flatMap { position[$0] } ?? 999 : min(offset, 999)
            let stage = Double(item.target.stage?.order ?? 0) / 4
            orders[item.id] = kind * 1e7 + near * 1e3 + Double(place) + stage + tie
        }
        return orders
    }

    // `anchor`의 바로 뒤나 바로 앞에 놓을 날과 자리다. 날은 `anchor`가 지금 보이는 날이다. `moving`은 옮기는 항목이라 이웃으로
    // 세지 않는다.
    public func planSlot(beside anchor: UUID, after: Bool, moving: [UUID], in exam: Exam) -> (day: LocalDate, order: Double)? {
        let orders = planOrders(of: exam)
        guard let item = exam.plan.first(where: { $0.id == anchor }), let at = orders[anchor] else { return nil }
        let day = shownDay(of: item)
        let others = exam.plan.filter { !$0.isRemoved && !moving.contains($0.id) && shownDay(of: $0) == day }.compactMap { orders[$0.id] }
        let order =
            after
            ? PlanOrder.after(at, next: others.filter { $0 > at }.min()) : PlanOrder.before(at, previous: others.filter { $0 < at }.max())
        return (day, order)
    }

    public func shownDay(of item: ExamPlanItem) -> LocalDate { item.shownDay(today: today, done: isDone(item)) }
}
