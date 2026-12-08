import FolioCore
import Foundation

public enum ExamPlan {
    public static func done(_ events: [(at: Date, event: PlanCheckEvent)]) -> Set<UUID> { Set(checkedAt(events).keys) }

    // 지금 체크되어 있는 항목과 그 체크를 한 때다. 이벤트는 여러 기기의 로그에서 순서 없이 들어오고, 같은 시각이면 뒤에 받은 것이 이긴다.
    // 체크를 거듭 적은 항목(손 체크 뒤의 자동 체크)은 처음 체크한 때를 지킨다. 그날 한 양을 처음 끝낸 날에 세기 위해서다.
    public static func checkedAt(_ events: [(at: Date, event: PlanCheckEvent)]) -> [UUID: Date] {
        var since: [UUID: Date] = [:]
        for (_, entry) in events.enumerated().sorted(by: { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }) {
            let (at, e) = entry
            if !e.done {
                since[e.itemId] = nil
            } else if since[e.itemId] == nil {
                since[e.itemId] = at
            }
        }
        return since
    }

    // 계획을 놓은 결과다. 액션이 시험에 그대로 쓴다.
    public struct Placement: Sendable, Equatable {
        public var plan: [ExamPlanItem]
        public var period: ExamPlanPeriod
        public var basis: ExamPlanBasis
    }
}

extension Exam {
    // 저장한 기간을 지금의 시험 날짜에 맞춘 것이다. 기간을 정한 적이 없으면 오늘부터 시험 전날까지다.
    public func fittedPeriod(today: LocalDate, examDay: LocalDate) -> ExamPlanPeriod {
        planPeriod?.fitted(before: examDay, from: planBasis?.examDay) ?? .standard(today: today, examDay: examDay)
    }

    // 항목을 옮겨 둘 수 있는 날은 오늘부터 시험 전날까지다. 날짜 고르기, 옮기기, 미루기가 이 목록 하나를 쓴다.
    public static func planDays(today: LocalDate, examDay: LocalDate) -> [LocalDate] {
        (0..<max(today.days(until: examDay), 0)).map { today.adding(days: $0) }
    }

    // 미루기는 그 항목만 다음 공부일로 옮긴다. 뒤 항목까지 밀면 시험 전에 끝나지 않으므로 다른 항목의 날은 바꾸지 않는다.
    // 못 하고 지난 항목은 오늘에 얹혀 있으므로 오늘의 다음 날로 간다.
    public static func postponedDay(of item: ExamPlanItem, today: LocalDate) -> LocalDate { max(item.day, today).adding(days: 1) }

    public mutating func postponePlan(_ items: [UUID], today: LocalDate) {
        for i in plan.indices where items.contains(plan[i].id) {
            plan[i].postponedFrom = plan[i].postponedFrom ?? plan[i].day
            plan[i].day = Self.postponedDay(of: plan[i], today: today)
            plan[i].edited = true
        }
    }

    // 앞당기기는 뒤 날의 항목을 오늘로 가져온다. 미뤘던 항목이 원래 날이나 그 앞으로 돌아오면 밀린 것이 아니다.
    public mutating func advancePlan(_ items: [UUID], today: LocalDate) {
        for i in plan.indices where items.contains(plan[i].id) && plan[i].day > today {
            plan[i].day = today
            plan[i].edited = true
            if let from = plan[i].postponedFrom, today <= from { plan[i].postponedFrom = nil }
        }
    }

    // 묶은 항목은 함께 풀므로 가장 늦은 항목의 날로 모은다. 앞 날에 두면 뒤 노트를 정독하기 전에 푼다. 다시 놓을 때 흩어지지 않도록
    // 옮긴 항목으로 남긴다.
    public mutating func gatherPlan(_ items: [UUID], today: LocalDate) {
        guard let day = plan.filter({ items.contains($0.id) }).map(\.day).max() else { return }
        for i in plan.indices where items.contains(plan[i].id) {
            if plan[i].day < today, day >= today { plan[i].postponedFrom = plan[i].postponedFrom ?? plan[i].day }
            plan[i].day = day
            plan[i].edited = true
        }
    }

    // 날짜를 직접 고른 항목은 그 날이 제날이다.
    public mutating func movePlan(_ items: [UUID], to day: LocalDate) {
        for i in plan.indices where items.contains(plan[i].id) {
            plan[i].day = day
            plan[i].edited = true
            plan[i].postponedFrom = nil
        }
    }

    // 이름을 붙인 항목은 다시 놓을 때 새 항목으로 바뀌어 이름을 잃지 않도록 옮긴 항목으로 남긴다. 빈 이름은 이름을 지운다.
    public mutating func renamePlan(_ items: [UUID], to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        for i in plan.indices where items.contains(plan[i].id) {
            plan[i].rowTitle = title.isEmpty ? nil : title
            plan[i].edited = true
        }
    }

    // 차례를 정한 항목은 다시 놓을 때 새 항목으로 바뀌어 자리를 잃지 않도록 옮긴 항목으로 남긴다.
    public mutating func orderPlan(_ items: [UUID], at order: Double) {
        for i in plan.indices where items.contains(plan[i].id) {
            plan[i].order = order
            plan[i].edited = true
        }
    }

    // 뺀 항목을 계획에 되돌린다. 날을 주지 않으면 뺄 때의 날에 둔다. 날을 고르면 옮긴 항목처럼 다시 놓아도 그 날에 남는다.
    public mutating func restorePlan(_ items: [UUID], to day: LocalDate?) {
        for i in plan.indices where items.contains(plan[i].id) { plan[i].removed = nil }
        if let day { movePlan(items, to: day) }
    }
}

extension CourseStudy {
    // 계획의 진행을 정하는 한 곳이다. 정독은 그 노트에 이은 카드 가운데 넘긴 카드를, 증명과 문제풀이는 그 노트의 문제집에 든 문제
    // 가운데 채점받은 문제를 센다. 둘 다 시험의 공부 기간이 시작한 뒤의 것만 센다. 카드가 없는 노트의 정독, 문제집을 만들지 않은
    // 단계, 그 밖의 항목은 체크뿐이라, 체크한 항목은 전체를 끝낸 것이고 아니면 한 것이 없다.
    public func progress(of item: ExamPlanItem) -> PlanProgress {
        let daily = daily(of: item)
        return PlanProgress(done: daily.days.values.reduce(0, +), total: daily.total)
    }

    // 항목을 공부일마다 한 양이다. 모두 더하면 그 항목의 진행이라, 진행과 날짜 칸이 같은 기록을 센다. 카드는 처음 넘긴 날에, 문제는
    // 처음 채점받은 날에 센다. 손으로 체크한 항목은 그날 나머지를 모두 끝낸 것이고, 체크한 뒤에 넘긴 카드와 받은 채점은 이미 끝낸
    // 양이라 다시 세지 않는다.
    public func daily(of item: ExamPlanItem) -> (days: [LocalDate: Int], total: Int) {
        let counted = counted(item).flatMap { $0.total > 0 ? $0 : nil }
        let total = counted?.total ?? 1
        var days: [LocalDate: Int] = [:]
        for day in counted?.days ?? [] { days[day, default: 0] += 1 }
        guard let checked = checkDays[item.id] else { return (days, total) }
        days = days.filter { $0.key <= checked }
        let rest = total - days.values.reduce(0, +)
        if rest > 0 { days[checked, default: 0] += rest }
        return (days, total)
    }

    // 저절로 세는 항목의 낱개(카드, 문제)를 한 공부일과 낱개의 수다. 셀 것이 없는 항목은 nil이다.
    private func counted(_ item: ExamPlanItem) -> (days: [LocalDate], total: Int)? {
        guard item.target.kind == .note, let note = item.target.id, let stage = item.target.stage, !isRepeat(item) else { return nil }
        let since = file.exams.first { $0.plan.contains { $0.id == item.id } }?.readStart
        func counts(_ day: LocalDate) -> Bool { since.map { day >= $0 } ?? true }
        guard let kind = ProblemKind(stage: stage) else {
            let cards = cards(ofNote: note)
            return (cards.compactMap { card in card.flips.first { counts($0.day) }?.day }, cards.count)
        }
        guard let booklet = file.booklet(note: note, kind: kind) else { return nil }
        let runs = file.gradingRuns(of: booklet)
        // 묶음에서 지워진 문제는 세지 않는다(`progress(of:since:)`).
        let listed = booklet.problems.compactMap { problems[$0] }
        return (listed.compactMap { record in record.attempts.first { runs.contains($0.runId) && counts($0.day) }?.day }, listed.count)
    }

    // 어제까지 틀려 오늘 다시 풀 문제다. 틀린 문제는 다음 공부일에 해설 없이 다시 푼다. 오늘 틀린 문제는 오늘 다시 맞혀도 오답에서
    // 빠지지 않으므로(`WrongFlow`) 여기 들지 않고 내일의 어제 오답이 된다.
    public var carriedWrong: [ProblemRecord] {
        allProblems.filter { r in WrongFlow.status(r.attempts.filter { $0.day < today }.map { ($0.day, !$0.verdict.isMistake) }).needsWork }
    }

    // 어제 오답의 진행이다. 전체는 오늘 공부일이 시작할 때 남아 있던 오답이고, 한 것은 그 가운데 오늘 다시 풀어 맞혀 오답에서 빠진
    // 문제다.
    public var wrongProgress: PlanProgress {
        let carried = carriedWrong
        return PlanProgress(done: carried.count { !$0.status.needsWork }, total: carried.count)
    }

    public func isDone(_ item: ExamPlanItem) -> Bool { progress(of: item).isDone }

    // 같은 노트의 같은 단계를 계획에 먼저 놓은 항목이 있다. 뺀 항목은 세지 않는다.
    public func isRepeat(_ item: ExamPlanItem) -> Bool {
        guard item.target.kind == .note, let exam = file.exams.first(where: { $0.plan.contains { $0.id == item.id } }) else { return false }
        return exam.plan.prefix { $0.id != item.id }.contains { $0.target == item.target && !$0.isRemoved }
    }

    // 과목에 남은 오답 문제 수다.
    public var wrongLeft: Int { allProblems.count { $0.status.needsWork } }

    // 모의고사는 족보 한 벌이므로 족보 묶음 수까지만 놓는다.
    public var mockSets: Int { file.problemSets.count { $0.source == .pastExam && !$0.problems.isEmpty } }

    // 기간을 주지 않으면 시험에 저장한 기간이고, 그것도 없으면 오늘부터 시험 전날까지다. 날짜가 없는 시험은 놓지 않는다.
    public func place(
        _ exam: Exam, period: ExamPlanPeriod? = nil, proofs: Set<UUID>, settings: Settings, calendar: Calendar
    ) -> ExamPlan.Placement? {
        guard let start = exam.start else { return nil }
        let examDay = settings.studyDay(of: start, calendar: calendar)
        let period = (period ?? exam.fittedPeriod(today: today, examDay: examDay)).fitted(before: examDay)
        let notes = file.planNotes(of: exam, proofs: proofs)
        let plan = ExamPlanner.plan(
            current: exam.plan, notes: notes, period: period, mocks: mockSets, today: today, examDay: examDay,
            placed: exam.planBasis != nil, isDone: isDone)
        return ExamPlan.Placement(plan: plan, period: period, basis: ExamPlanBasis(period: period, notes: notes, examDay: examDay))
    }

    // 날짜가 없는 시험은 계획이 없어 옮길 날도 없다.
    public func planDays(of exam: Exam, settings: Settings, calendar: Calendar) -> [LocalDate] {
        guard let start = exam.start else { return [] }
        return Exam.planDays(today: today, examDay: settings.studyDay(of: start, calendar: calendar))
    }

    // 시험 하나의 줄이다. 같은 노트의 같은 날 단계가 한 줄이고, 못 하고 지난 단계는 오늘 줄에 얹힌다.
    public func planRows(of exam: Exam) -> [PlanRow] {
        struct Key: Hashable {
            var target: String
            var day: LocalDate
            // 한 노트의 단계도 자리가 다르면 따로 선 줄이다.
            var order: Double?
        }
        let orders = planOrders(of: exam)
        let order = Dictionary(file.examNotes(of: exam).enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        var rows: [Key: PlanRow] = [:]
        var keys: [Key] = []
        var names: [Key: String] = [:]
        var ids: Set<String> = []
        for item in exam.plan where !item.isRemoved {
            let progress = progress(of: item)
            let done = progress.isDone
            let day = item.shownDay(today: today, done: done)
            // 노트의 단계는 노트로 묶고, 그 밖의 항목은 항목마다 한 줄이다.
            // 묶은 문제풀이는 노트를 넘어 한 줄이고, 정독은 노트마다의 줄에 남는다.
            // 이름을 붙인 노트 단계는 같은 날 같은 이름끼리 노트를 넘어 한 줄이다.
            let joined = joinedBooklet(of: item)
            let named = item.target.kind == .note && joined == nil ? item.rowTitle : nil
            let target =
                named.map { "title:\($0)" }
                ?? (joined?.id ?? (item.target.kind == .note ? item.target.id ?? item.id : item.id)).uuidString
            let alone = item.target.kind == .note && joined == nil && named == nil
            let key = Key(target: target, day: day, order: alone ? item.order : nil)
            let order = orders[item.id] ?? 0
            let note = item.target.kind == .note ? item.target.id : nil
            var step = PlanRow.Step(item: item.id, stage: item.target.stage, progress: progress, note: note)
            step.again = isRepeat(item)
            let late = item.lateFrom(today: today, done: done)
            if var row = rows[key] {
                row.steps.append(step)
                row.lateFrom = [row.lateFrom, late].compactMap { $0 }.min()
                // 이름으로 묶은 줄은 첫 항목의 자리에 선다. 가장 앞선 노트의 자리로 당기면 차례를 정한 적 없는 예전 계획의
                // 줄이 자리를 바꾼다.
                if named == nil { row.order = min(row.order, order) }
                rows[key] = row
                continue
            }
            let kind: PlanRow.Kind =
                switch item.target.kind {
                case .note: joined.map { .joined($0.noteId) } ?? .note(item.target.id ?? item.id)
                case .makeNote: .makeNote(unit: item.target.id ?? item.id)
                case .mock: .mock
                case .custom: .custom
                }
            let unit = item.target.kind == .makeNote ? item.target.id.flatMap { id in file.units.first { $0.id == id } } : nil
            // 나뉜 단계의 줄은 같은 노트의 같은 날 줄이 둘이라 항목으로 가른다.
            let base = "\(exam.id)-\(key.target)-\(day)"
            rows[key] = PlanRow(
                id: ids.insert(base).inserted ? base : "\(base)-\(item.id)", courseId: file.course.id, examId: exam.id, kind: kind,
                title: joined.map { file.bookletTitle(note: $0.noteId, kind: $0.kind) } ?? defaultTitle(of: item),
                subject: unit?.title, day: day, lateFrom: late, steps: [step], order: order)
            if let named { names[key] = named }
            keys.append(key)
        }
        func noteTitle(_ id: UUID?) -> String { id.flatMap { id in file.notes.first { $0.id == id } }?.title ?? "" }
        return keys.compactMap { key in rows[key].map { (key, $0) } }.map { key, row in
            var row = row
            row.steps.sort { a, b in
                (a.note.flatMap { order[$0] } ?? Int.max, a.stage ?? .read) < (b.note.flatMap { order[$0] } ?? Int.max, b.stage ?? .read)
            }
            guard case .note(let note) = row.kind else { return row }
            let held = Set(row.steps.map(\.item))
            // 문제집으로 묶은 문제풀이는 언제나 묶음 줄에 서서 노트의 줄로 합쳐지지 않는다.
            row.apart = exam.plan.filter { item in
                item.target.kind == .note && item.target.id == note && !item.isRemoved && !held.contains(item.id)
                    && joinedBooklet(of: item) == nil
            }
            .map(\.id)
            let task = PlanRow.task(note: row.title, labels: row.steps.compactMap(\.label))
            guard let name = names[key] else {
                (row.title, row.topic) = task
                return row
            }
            row.title = name
            guard row.spansNotes else {
                row.topic = task.topic
                return row
            }
            // 묶은 줄은 노트를 번호로 부른다. 번호가 없는 노트는 이름 그대로다.
            for i in row.steps.indices {
                let title = noteTitle(row.steps[i].note)
                row.steps[i].name = PlanRow.numbered(title)?.number ?? title
            }
            var seen: Set<String> = []
            row.topic = row.steps.compactMap(\.name).filter { seen.insert($0).inserted }.joined(separator: ", ")
            return row
        }
        .enumerated().sorted { ($0.element.day, $0.element.order, $0.offset) < ($1.element.day, $1.element.order, $1.offset) }
        .map(\.element)
    }

    public func joinedBooklet(of item: ExamPlanItem) -> Booklet? {
        guard item.target.kind == .note, let note = item.target.id, let kind = item.target.stage.flatMap(ProblemKind.init(stage:)) else {
            return nil
        }
        return file.joinedBooklet(of: note, kind: kind)
    }

    // 묶을 수 있는 문제풀이다. 이 시험의 끝내지 않은 문제풀이와 `row`에 이미 묶인 것이고, 정리 노트의 차례다.
    public func joinable(_ row: PlanRow, in exam: Exam) -> [ExamPlanItem] {
        guard row.steps.contains(where: { $0.stage == .solve && !$0.isDone }) else { return [] }
        let order = file.planOrder(of: exam)
        return exam.plan.filter { item in
            !item.isRemoved && item.target.kind == .note && item.target.stage == .solve
                && (row.steps.contains { $0.item == item.id } || !isDone(item))
        }
        .sorted { a, b in
            (a.target.id.flatMap(order.firstIndex) ?? Int.max) < (b.target.id.flatMap(order.firstIndex) ?? Int.max)
        }
    }

    private func defaultTitle(of item: ExamPlanItem) -> String {
        switch item.target.kind {
        case .note: item.target.id.flatMap { id in file.notes.first { $0.id == id } }?.title ?? String(localized: .examPlanTitleNote)
        case .makeNote: String(localized: .examPlanTitleMakeNote)
        case .mock, .custom: file.title(of: item)
        }
    }

    // 어제까지의 오답이 있으면 오늘의 맨 앞 줄이다. 모두 다시 맞힌 뒤에도 그날은 끝낸 줄로 남는다. 다른 줄처럼 그날 한 일이
    // 보여야 하기 때문이다.
    public var wrongRow: PlanRow? {
        let progress = wrongProgress
        guard progress.total > 0 else { return nil }
        return PlanRow(
            id: "wrong-\(file.course.id)", courseId: file.course.id, examId: nil, kind: .wrong(progress),
            title: String(localized: .examPlanTitleWrong), subject: nil, day: today, lateFrom: nil, steps: [])
    }

    // 지난 시험의 못 한 항목은 계획에서 뺀다. 시험이 끝나면 밀린 것이 아니라 끝난 것이다.
    public func plannedExams(now: Date, calendar: Calendar) -> [Exam] {
        file.exams.filter { !$0.plan.isEmpty && !$0.isOver(now: now, today: today, calendar: calendar) }
            .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
    }

    // 시험이 여럿이면 가까운 시험의 줄이 앞에 오고, 오늘의 줄은 종류로 다시 줄 세운다.
    public func planBoard(_ exams: [Exam]) -> PlanBoard {
        let rows = exams.flatMap(planRows(of:))
        let days = Set(rows.map(\.day).filter { $0 > today }).sorted()
        return PlanBoard.merged([
            PlanBoard(
                today: (wrongRow.map { [$0] } ?? []) + rows.filter { $0.day == today },
                next: days.map { day in PlanBoard.Day(day: day, rows: rows.filter { $0.day == day }) })
        ])
    }
}

extension CourseFile {
    // 계획에 선 노트의 차례다. 범위의 정리 노트가 이름 차례로 앞에 오고, 범위에서 빠졌지만 계획에 남은 노트가 같은 차례로 뒤에 온다.
    public func planOrder(of exam: Exam) -> [UUID] {
        let scoped = examNotes(of: exam).map(\.id)
        let planned = Set(exam.plan.filter { $0.target.kind == .note && !$0.isRemoved }.compactMap(\.target.id))
        let rest = notes.filter { planned.contains($0.id) && !scoped.contains($0.id) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return scoped + rest.map(\.id)
    }

    // 앱이 놓은 항목은 제목을 저장하지 않고 대상에서 이름을 만든다. 노트 이름을 바꾸면 계획에도 바로 보인다.
    public func title(of item: ExamPlanItem) -> String {
        if !item.title.isEmpty { return item.title }
        switch item.target.kind {
        case .note:
            let name = item.target.id.flatMap { id in notes.first { $0.id == id } }?.title ?? String(localized: .examPlanTitleNote)
            return item.target.stage.map { String(localized: .examPlanTitleStage(name, $0.label)) } ?? name
        case .makeNote:
            guard let unit = item.target.id.flatMap({ id in units.first { $0.id == id } }) else {
                return String(localized: .examPlanTitleMakeNote)
            }
            return String(localized: .examPlanTitleMakeNoteFor(unit.title))
        case .mock: return String(localized: .examPlanTitleMock)
        case .custom: return item.title
        }
    }
}
