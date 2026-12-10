import FolioCore
import Foundation

// 과목 목록의 행 끝에 적는, 그 과목에서 가장 가까운 일 하나다.
public enum CourseNearest: Equatable, Sendable {
    case ongoing
    case overdue(count: Int)
    // 공부일로 센 남은 날이다. 오늘과 내일만 센다.
    case due(days: Int, count: Int)
    case classToday(Date)
    case exam(days: Int)

    public init?(
        _ file: CourseFile, ongoing: Bool, planned: [Date] = [], now: Date, settings: Settings, calendar: Calendar
    ) {
        let days = { (date: Date) in DateTimeText.days(date, from: now, settings: settings, calendar: calendar) }
        let dueDays = { (date: Date) in DateTimeText.days(date, from: now, as: .deadline, settings: settings, calendar: calendar) }
        let open = file.assignments.filter(\.status.isOpen).compactMap(\.due)
        let overdue = open.filter { $0 < now }.count
        let due = { (day: Int) in open.filter { $0 >= now && dueDays($0) == day }.count }
        let next = file.nextClass(after: now, suggested: planned)?.date
        let exam = file.sittingExams.compactMap(\.start).filter { days($0) >= 0 && ($0 > now || days($0) > 0) }.min().map(days)

        if ongoing {
            self = .ongoing
        } else if overdue > 0 {
            self = .overdue(count: overdue)
        } else if due(0) > 0 {
            self = .due(days: 0, count: due(0))
        } else if exam == 0 {
            self = .exam(days: 0)
        } else if let next, days(next) == 0 {
            self = .classToday(next)
        } else if due(1) > 0 {
            self = .due(days: 1, count: due(1))
        } else if let exam, ExamUrgency(days: exam, settings: settings.urgency) < .later {
            self = .exam(days: exam)
        } else {
            return nil
        }
    }

    public var tone: StatusTone {
        switch self {
        case .overdue: .bad
        case .due(let days, _): days == 0 ? .bad : .plain
        case .ongoing: .caution
        case .classToday, .exam: .plain
        }
    }
}
