import FolioActions
import FolioDomain
import FolioLMS
import Foundation

extension Workspace {
    var lmsInbox: LMSInbox {
        guard let snapshot = lms.snapshot else { return LMSInbox() }
        return LMSInbox.build(
            snapshot, settings: settings.lms, courses: courses.map(\.file), now: now,
            soonDays: settings.urgency.assignmentSoonDays, kinds: settings.assignmentKindTable)
    }

    // 과목 열 끝의 LMS 강의실 행이다. 받을 때 이 과목을 고른 강의실만 보이고, 수는 그 강의실의 처리할 것이다.
    func lmsRooms(of course: UUID) -> [(classroom: LMSClassroom, waiting: Int)] {
        guard let snapshot = lms.snapshot else { return [] }
        let rooms = settings.lms.classrooms(of: course, in: snapshot)
        guard !rooms.isEmpty else { return [] }
        let board = proposalBoard
        return rooms.map { ($0, board.room($0.id)?.proposals.count ?? 0) }
    }

    var lmsLastSync: String {
        guard let at = lms.snapshot?.at, at > .distantPast else { return String(localized: .lmsNeverSynced) }
        return String(localized: .lmsLastSync(lmsTime(at)))
    }

    func lmsTime(_ date: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return date.formatted(date: .omitted, time: .shortened) }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let day: Date.FormatStyle =
            sameYear ? .dateTime.month().day().weekday(.abbreviated) : .dateTime.year().month().day().weekday(.abbreviated)
        return date.formatted(day.hour().minute())
    }

    // LMS에서 낸 받은 과제는 묻지 않고 제출함으로 바꾼다. 파일을 옮기거나 지우지 않고, 기록이 남아 되돌릴 수 있다.
    // 처음 보는 강의실은 지금 있는 자료와 공지를 숨긴다. 그래야 새 학기에 오래된 글 수백 개를 제안하지 않는다. 남은 과제는
    // 계속 제안한다.
    // 사용자가 누른 "지금 확인"이다. 일(`Jobs`)로 돌려 진행 중을 보이고 멈출 수 있게 한다. 주기 확인과 같은 읽기를 쓰므로,
    // 주기 확인이 도는 중이면 `LMSConnection.sync`가 두 번째 읽기를 시작하지 않는다.
    func startLMSSync() { jobs.start(.lms) { [self] in await syncLMS() } }

    var lmsSyncRun: JobRun? { job(.lms) }

    func syncLMS() async {
        let (known, files, at) = (settings.lms, courses.map(\.file), now)
        guard
            let snapshot = await lms.sync(attachments: {
                LMSInbox.pagesToRead($0, settings: known, courses: files, now: at)
            })
        else { return }
        if Task.isCancelled { return }
        let new = settings.lms.unseen(in: snapshot).map(\.id)
        if !new.isEmpty { run(LMSSeen(classrooms: new, items: new.flatMap(snapshot.current(in:)).map(\.description)), automatic: true) }
        let submitted = LMSInbox.submissions(snapshot, settings: settings.lms, courses: courses.map(\.file))
        if !submitted.isEmpty { run(LMSSubmitted(items: submitted), automatic: true) }
    }
}
