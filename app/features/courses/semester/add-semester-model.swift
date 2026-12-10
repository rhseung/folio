import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Observation

@MainActor @Observable
final class AddSemesterModel {
    let workspace: Workspace
    var year: Int
    var term: Term
    var start: Date
    var end: Date
    var isLeave = false
    var leaveReason = ""

    init(workspace: Workspace) {
        self.workspace = workspace
        let calendar = workspace.calendar
        let newest = workspace.semesters.first.map { (year: $0.year, term: $0.term) }
        let next = Term.next(after: newest, now: workspace.now, calendar: calendar)
        (year, term) = next
        start = workspace.now
        end = calendar.date(byAdding: .month, value: next.term.months, to: workspace.now) ?? workspace.now
    }

    var exists: Bool { workspace.transcript.semesters.contains { $0.year == year && $0.term == term } }

    var note: String? {
        if exists { return String(localized: .semesterAddExists) }
        if isLeave { return String(localized: .semesterAddLeaveNote) }
        return SemesterFolder(year: year, term: term).map { String(localized: .semesterFolderNote($0.name)) }
    }

    private var reason: String { leaveReason.trimmingCharacters(in: .whitespaces) }

    var disabled: Bool { exists || (isLeave && reason.isEmpty) }

    func add() -> UUID? {
        let c = workspace.calendar
        // 휴학 학기는 몇 해 뒤까지 미리 적으므로 날짜를 넣지 않는다. 날짜가 없는 휴학 학기는 지금 학기가 되지 않는다.
        if isLeave { return workspace.run(SemesterAdd(year: year, term: term, leave: reason))?.made }
        return workspace.run(SemesterAdd(year: year, term: term, start: LocalDate(start, in: c), end: LocalDate(end, in: c)))?.made
    }
}
