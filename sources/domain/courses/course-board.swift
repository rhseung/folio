import FolioCore
import Foundation

extension Exam {
    // 날이 바뀔 때가 아니라 시험이 끝났을 때 지난 것으로 본다. 오늘 아침에 끝난 시험은 다가오는 시험이 아니다.
    // 응시하지 않는 시험도 지난 시험으로 본다. 다가오는 시험, 계획, 알림이 모두 이 판단 하나로 그 시험을 뺀다.
    public func isOver(now: Date, today: LocalDate, calendar: Calendar) -> Bool {
        if isSkipped { return true }
        if let end { return end < now }
        return start.map { LocalDate($0, in: calendar) < today } ?? false
    }
}

extension CourseFile {
    // 응시하는 시험이다. 다가오는 시험을 날짜로 고르는 곳은 이 목록에서 고른다.
    public var sittingExams: [Exam] { exams.filter { !$0.isSkipped } }

    public func sessions(pointingAt note: UUID?) -> [Session] {
        guard let note else { return [] }
        return sessions.filter { $0.roughNoteId == note || $0.reviewNoteId == note }.sorted(by: Session.inOrder)
    }

    public func sessionSpan(of note: UUID?, calendar: Calendar) -> String? {
        let linked = sessions(pointingAt: note)
        guard let first = linked.first, let last = linked.last else { return nil }
        let day = { (s: Session) in self.day(of: s, calendar: calendar) }
        return first.id == last.id ? day(first) : String(localized: .sessionSpan(day(first), day(last)))
    }

    // `order`는 형제 사이의 순서일 뿐이라서, 이 값만으로 정렬하면 장과 그 아래 단원이 뒤섞인다.
    public func units(of note: NoteMeta) -> [Unit] {
        UnitTree.outline(units).map(\.unit).filter { note.unitIds.contains($0.id) }
    }
}
