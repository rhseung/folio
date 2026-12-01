import FolioCore
import FolioDomain
import Foundation
import Testing

struct CourseNearestTests {
    let device = UUID()
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 9 * 3600) ?? .gmt
        return c
    }()

    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    func course(due: [Date] = [], exams: [Date] = []) -> CourseFile {
        var file = CourseFile(course: Course(device: device, at: at(1, 9), title: "그래프 이론"))
        file.assignments = due.map { Assignment(device: device, at: at(1, 9), title: "HW", due: $0) }
        file.exams = exams.map { Exam(device: device, at: at(1, 9), title: "기말", start: $0) }
        return file
    }

    func nearest(_ file: CourseFile, ongoing: Bool = false, now: Date) -> CourseNearest? {
        CourseNearest(file, ongoing: ongoing, now: now, settings: Settings(), calendar: calendar)
    }

    @Test func theMostPressingThingWins() {
        let now = at(4, 10)
        let busy = course(due: [at(3, 23), at(4, 23), at(4, 22)], exams: [at(5, 9)])
        #expect(nearest(busy, ongoing: true, now: now) == .ongoing)
        #expect(nearest(busy, now: now) == .overdue(count: 1))
        #expect(nearest(course(due: [at(4, 23), at(4, 22)], exams: [at(4, 12)]), now: now) == .due(days: 0, count: 2))
        #expect(nearest(course(due: [at(5, 23)], exams: [at(4, 12)]), now: now) == .exam(days: 0))
        #expect(nearest(course(due: [at(5, 23)], exams: [at(5, 9)]), now: now) == .due(days: 1, count: 1))
        #expect(nearest(course(exams: [at(5, 9)]), now: now) == .exam(days: 1))
        #expect(nearest(course(due: [at(8, 23)]), now: now) == nil)
    }

    @Test func dueDaysCountStudyDays() {
        let file = course(due: [at(5, 12)])
        #expect(nearest(file, now: at(5, 3, 59)) == .due(days: 1, count: 1))
        #expect(nearest(file, now: at(5, 4)) == .due(days: 0, count: 1))
    }

    @Test func anExamThatStartedIsNotComing() {
        let file = course(exams: [at(4, 9)])
        #expect(nearest(file, now: at(4, 8)) == .exam(days: 0))
        #expect(nearest(file, now: at(4, 10)) == nil)
    }
}
