import FolioAI
import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Observation

#if os(iOS)
import UIKit
#endif

@MainActor @Observable
final class Workspace {
    private(set) var gist: GISTStore?
    private(set) var transcript = Transcript()
    private(set) var catalog = Catalog()
    // 읽지 못한 공유 문서(`transcript.json`, `catalog.json`, `settings.json`)의 파일 이름이다. 그 문서는 전에 보이던 값이나 빈
    // 값으로 보이므로, 액션이 그 문서를 쓰지 않게 컨텍스트에 넘긴다(`ActionContext.unread`).
    private(set) var unread: Set<String> = []
    var catalogLoaded: Bool { !unread.contains(StandardLayout.catalogFile) }
    private(set) var settings = Settings()
    private(set) var courses: [LoadedCourse] = []
    // 공부 기록(풀이, 카드, 본 쪽, 계획 체크)만 과목마다 들고 있다. 화면이 그릴 때마다 로그 전체를 읽지 않기 위해서다.
    private(set) var studyEvents: [UUID: [LoggedEvent]] = [:]
    // `study(of:)`는 그릴 때마다 불리고 카드 파일을 단원마다 읽으므로, 입력이 그대로인 동안 같은 값을 돌려준다.
    @ObservationIgnored var studyCache: [UUID: (key: StudyKey, study: CourseStudy)] = [:]
    private var changeLog: [LoggedEvent] = []
    private(set) var history = History()
    var error: String?
    @ObservationIgnored var reportedFailures: Set<FailureSummary.Item> = []
    var showsFirstRun = false
    var folderTrouble: FolderTrouble?
    @ObservationIgnored var folderWait: Task<Void, Never>?
    // 연결 설정과 API key는 관찰되지 않는 곳(UserDefaults, keychain)에 있으므로, 이 값을 올리지 않으면 `claudeReady`를 읽는
    // 뷰가 낡은 답을 유지한다.
    var claudeRevision = 0
    // Models API에서 읽은 모델이다. 읽기 전이나 읽지 못했으면 비어 있고, 메뉴는 작업 표의 모델만 보인다.
    var claudeModels: [ModelInfo] = []
    @ObservationIgnored var claudeModelsRevision: Int?
    // 노트와 카드 목록은 디스크에서 파일을 읽으므로 `courses`만 관찰해서는 바뀐 것을 알 수 없다.
    private(set) var notesRevision = 0
    private(set) var studyRevision = 0
    private(set) var dataRevision = 0
    var gradesUnlocked = false
    @ObservationIgnored var gradeRelock: Task<Void, Never>?
    let recorder = LectureRecorder()
    var finishingRecordings = Set<UUID>()
    var wrapUpAsk: ClassWrapUpAsk?
    var classStartAsk: ClassStartAsk?
    @ObservationIgnored var classStartDone: [String: Set<ClassStart.Step>] = [:]
    @ObservationIgnored var classRecordingStop: ClassRecordingStop?
    var splitAsk: UUID?
    @ObservationIgnored var recoveryTried = Set<UUID>()
    // 테스트, 미리보기, 렌더가 처음 쓰기 전에 자기 폴더를 줄 수 있도록 lazy로 둔다. 주지 않으면 이 Mac의 끝나지 않은 녹음을
    // 픽스처로 복구하지 않고 그 자리에서 멈춘다(`LocalFolders`).
    @ObservationIgnored lazy var pendingRecordings = PendingRecordings(url: LocalFolders.applicationSupport("Recording", perGIST: true))
    let transcriptions = TranscriptionQueue()
    let jobs = Jobs()
    let extractor = ProblemExtractor()
    // 문제집에 넣을 그림(SVG)을 PDF 한 쪽으로 그린다. 그리지 못하면 nil이다. 테스트는 WebKit 없이 그리는 것으로 바꾼다.
    @ObservationIgnored var drawsFigure: @MainActor (String) async -> Data? = { try? await FigurePDF.render($0) }
    var releaseNotes = ReleaseNotes()
    var lms = LMSConnection()
    var diagnostics = DiagnosticLog()
    @ObservationIgnored private(set) lazy var refresher = FolderRefresher(workspace: self)
    // 화면에 보이는 문서가 바뀐 횟수다. main actor 밖에서 읽는 동안 이 값이 바뀌면 읽은 것이 화면보다 옛것일 수 있다.
    @ObservationIgnored private(set) var shown = 0
    let writes = WriteLane()

    let device = LocalDevice.id()
    // 변경 기록에 적는 기기의 종류다.
    static var machine: String {
        #if os(iOS)
        UIDevice.current.model
        #else
        "Mac"  // strings: data, device kind like UIDevice.model
        #endif
    }
    var calendar = Calendar.current
    var pinnedNow: Date?
    var now: Date { pinnedNow ?? .now }
    let clock = LiveClock()
    // 모든 페이지가 그릴 때 읽는 `now`와 분리해야 그 페이지들이 분마다 다시 그려지지 않는다.
    var liveNow: Date { pinnedNow ?? clock.now }

    static let bookmarkKey = "folio.gistBookmark"
    static let pathKey = "folio.gistPath"
    // 샌드박스 앱의 `UserDefaults.standard`는 컨테이너 안에 있어 CLI가 읽지 못한다(macOS가 다른 앱의 컨테이너를 막는다).
    // 그래서 연 폴더의 경로를 이 도메인에도 쓴다. 샌드박스 밖의 `~/Library/Preferences`에 쓰려면 `folio-mac.entitlements`의
    // shared-preference 예외가 필요하고, CLI의 `CLI.sharedDefaults`와 이름이 같아야 한다.
    static let sharedDefaults = "com.rhseung.folio.shared"  // strings: data, preferences domain
    nonisolated static let environmentKey = "FOLIO_GIST"

    init() {
        // 테스트 host와 Xcode 미리보기는 저장된 폴더를 열면 안 된다. 그 폴더는 실제 GIST 폴더다.
        let env = ProcessInfo.processInfo.environment
        if LocalFolders.isIsolated(env) { return }
        // MetricKit은 한 번 보낸 보고를 다시 보내지 않는다. 픽스처로 돌린 앱이 받으면 사용자의 보고가 임시 폴더로 사라진다.
        if env[Self.environmentKey] == nil { diagnostics.start() }
        if let path = env[Self.environmentKey] {
            open(URL(filePath: path, directoryHint: .isDirectory), remember: false)
        } else {
            openAtLaunch()
        }
        #if DEBUG
        if FirstRunDebug.requested { showsFirstRun = true }
        #endif
    }

    // 테스트, 미리보기, 픽스처 실행(`FOLIO_GIST`)은 자기 폴더를 연다. 그 폴더를 기억하면 다음 실제 실행이 픽스처를 연다.
    nonisolated static var remembersFolders: Bool {
        let env = ProcessInfo.processInfo.environment
        return !LocalFolders.isIsolated(env) && env[environmentKey] == nil
    }

    func open(_ url: URL, remember: Bool = true) {
        // 앱이 실행되는 동안 접근을 계속 연다. iPadOS는 Files에서 고른 폴더에 이를 요구한다.
        _ = url.startAccessingSecurityScopedResource()
        if Self.remembersFolders {
            if remember, let data = FolderBookmark.make(url) {
                UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            }
            UserDefaults.standard.set(url.path(percentEncoded: false), forKey: Self.pathKey)
            #if os(macOS)
            UserDefaults(suiteName: Self.sharedDefaults)?.set(url.path(percentEncoded: false), forKey: Self.pathKey)
            #endif
        }
        folderTrouble = nil
        folderWait?.cancel()
        let store = GISTStore(url: url)
        // 읽지 못한 문서는 전에 보이던 값을 둔다. 다른 폴더를 열 때 비우지 않으면 새 폴더에 이전 폴더의 성적표와 설정이 보인다.
        if gist?.url != url {
            (transcript, catalog, settings) = (Transcript(), Catalog(), Settings())
            (courses, studyEvents, studyCache, unread) = ([], [:], [:], [])
            (changeLog, history) = ([], History())
        }
        gist = store
        refresher.watch(store)
        reload()
    }

    // 폴더를 열 때, 이 앱의 액션이 폴더 구조나 공유 문서를 바꿨을 때, 사용자가 다시 읽기를 눌렀을 때 부른다. 부른 쪽이 바로
    // 다음 줄에서 읽은 값을 쓰므로 main actor에서 읽는다. 앱 밖의 변경은 `FolderRefresher`가 main actor 밖에서 읽는다.
    func reload() {
        guard let gist else { return }
        let reading = Breadcrumbs.shared.during("reload") { gist.read() }  // strings: data, breadcrumb
        show(reading)
        reread([.folder, .notes, .study])
        recoverRecordings()
        if !reading.waiting.isEmpty || reading.courses?.contains(where: { $0.conflicts == .away }) == true { refresher.refresh() }
    }

    // 읽지 못한 파일은 전에 보이던 값을 유지하고 보고한다. 그렇지 않으면 모든 과목이 사라지거나, 빈 파일로 대신 읽혀 다음
    // 저장이 실제 파일을 덮어쓴다. 아직 iCloud에 있는 파일도 전의 값을 두지만 보고하지 않는다. 내려받으면 다시 읽는다. 값이
    // 그대로면 다시 넣지 않아, 바뀐 것이 없는 다시 읽기가 화면을 다시 그리지 않는다. 바뀐 것이 있으면 true다.
    @discardableResult
    func show(_ reading: FolderReading) -> Bool {
        var failures = reading.failures.map {
            FailureSummary.Item(name: $0.file ?? String(localized: .workspaceCourseFolders), reason: $0.reason, trace: $0.trace)
        }
        var changed = false
        if let read = reading.transcript, read != transcript { (transcript, changed) = (read, true) }
        if let read = reading.catalog, read != catalog { (catalog, changed) = (read, true) }
        if let read = reading.settings, read != settings { (settings, changed) = (read, true) }
        if let read = reading.changes, read != changeLog {
            changeLog = read
            if showHistory() { changed = true }
        }
        let missing: [(Bool, String)] = [
            (reading.transcript == nil, StandardLayout.transcriptFile), (reading.catalog == nil, StandardLayout.catalogFile),
            (reading.settings == nil, StandardLayout.settingsFile),
        ]
        let unread = Set(missing.filter(\.0).map(\.1))
        if unread != self.unread { self.unread = unread }

        if let read = reading.courses {
            var seen = Set<UUID>()
            var loaded: [LoadedCourse] = []
            var events: [UUID: [LoggedEvent]] = [:]
            for course in read {
                guard
                    var entry = course.document.map({ LoadedCourse(store: course.store, document: $0) })
                        ?? courses.first(where: { $0.store.url == course.store.url })
                else { continue }
                if course.conflicts == .here {
                    do {
                        // folio:not-an-action iCloud conflict copies are merged by item ID before the course is shown
                        if try course.store.resolveConflicts() {
                            entry.document = try course.store.load()
                            refresher.wrote(course.store.courseFileURL)
                        }
                    } catch {
                        failures.append(
                            .init(name: course.store.url.lastPathComponent, reason: ErrorReason(error), trace: ErrorTrace(error)))
                    }
                }
                guard seen.insert(entry.id).inserted else {
                    failures.append(
                        .init(name: course.store.url.lastPathComponent, reason: .message(String(localized: .workspaceDuplicateCourseId))))
                    continue
                }
                loaded.append(entry)
                events[entry.id] = course.studyEvents ?? studyEvents[entry.id] ?? []
            }
            let same =
                loaded.count == courses.count
                && zip(loaded, courses).allSatisfy { new, old in
                    new.store.url == old.store.url && new.document.fileVersion == old.document.fileVersion && new.file == old.file
                }
            if !same { (courses, changed) = (loaded, true) }
            if events != studyEvents { (studyEvents, changed) = (events, true) }
        }

        report(reading: failures)
        shown += 1
        return changed
    }

    @discardableResult
    private func showHistory() -> Bool {
        let new = changeLog.history(now: now, calendar: calendar)
        guard new != history else { return false }
        history = new
        return true
    }

    // 노트와 카드는 문서에 없고 화면이 디스크에서 읽으므로, 값을 올려 열린 화면이 다시 읽게 한다.
    func reread(_ change: OutsideChange) {
        if change.contains(.notes) { notesRevision += 1 }
        if change.contains(.study) { studyRevision += 1 }
        if !change.isEmpty { dataRevision += 1 }
    }

    // MARK: Queries

    func semester(of course: Course) -> Semester? {
        transcript.semesters.first { $0.id == course.semesterId }
    }

    var semesters: [Semester] {
        transcript.semesters
            .filter { $0.term != .credited }
            .sorted { $0.order > $1.order }
    }

    var currentSemester: Semester? { semesters.current(on: LocalDate(now, in: calendar)) }

    var currentCourses: [LoadedCourse] { currentSemester.map { courses(in: $0) } ?? [] }

    func courses(in semester: Semester) -> [LoadedCourse] {
        courses.filter { $0.file.course.semesterId == semester.id }.sorted { $0.title < $1.title }
    }

    func sidebarCourses(in semester: Semester) -> [LoadedCourse] {
        let byId = Dictionary(courses(in: semester).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return SidebarOrder.arrange(courses(in: semester).map(\.id), by: settings.sidebar.courses).compactMap { byId[$0] }
    }

    func moveSidebarCourses(in semester: Semester, from source: IndexSet, to destination: Int) {
        guard let first = source.first else { return }
        var new = settings
        new.sidebar.move(sidebarCourses(in: semester).map(\.id), from: first, to: destination)
        saveSettings(new)
    }

    func course(_ id: UUID) -> LoadedCourse? {
        courses.first { $0.id == id }
    }

    var allCourses: [Course] { courses.map(\.file.course) }
    // 평점을 세는 과목 목록이다. 재수강으로 밀려난 성적은 R이고, `expected`는 가정 성적까지 넣는다.
    var settledCourses: [Course] { GPACalculator.settled(allCourses, catalog: catalog) }
    var expectedCourses: [Course] { GPACalculator.settled(allCourses, catalog: catalog, expected: true) }

    func ongoingClass(at now: Date) -> TodaySummary.OngoingClass? {
        TodaySummary.ongoingClass(in: currentCourses.map(\.file), at: now, calendar: calendar)
    }

    // MARK: Semesters and courses

    func folderName(title: String, codes: [UUID], number: String) -> String? {
        try? CourseRename.folderName(title: title, codes: codes, number: number, catalog: catalog)
    }

    // MARK: Checks

    private func checkContext() -> ActionContext? {
        guard let gist else { return nil }
        let ctx = ActionContext(
            gist: gist, device: device, now: now, calendar: calendar, dryRun: true,
            courses: Dictionary(courses.map { ($0.id, $0.store) }, uniquingKeysWith: { a, _ in a }))
        ctx.preload(courses: courses.map(\.document), transcript: transcript, catalog: catalog, settings: settings)
        ctx.unread = unread
        ctx.drawsFigure = Self.drawsBeforeRunning
        return ctx
    }

    // 검사에서는 앱을 그림을 그릴 수 있는 곳으로 본다. 앱은 문제집을 만드는 액션을 돌리기 전에 그림을 그려 빌드한 PDF를
    // 넘기기 때문이다(`prebuilt`). 이것이 없으면 그림이 든 문제집의 검사가 그릴 수 없다는 이유로 막힌다. dry run은 그리지
    // 않으므로 불리지 않고, 실제 실행의 컨텍스트(`runThrowing`)에는 넣지 않는다. 빌드하지 않은 액션을 그대로 돌리면 액션이
    // 그릴 수 없다고 거절한다.
    nonisolated static func drawsBeforeRunning(_ svg: String) -> Data? { nil }

    func refusal(_ action: some Action) -> String? {
        guard let ctx = checkContext() else { return String(localized: .workspaceNoGist) }
        do {
            try action.run(ctx)
            return nil
        } catch {
            return ErrorReason(error).text
        }
    }

    // 같은 dry run을 함께 쓰므로 각 액션은 앞의 액션이 남긴 course.json으로 검사된다. 노트의 글은 이어지지 않는다. dry run은
    // 파일을 쓰지 않으므로, 같은 노트를 다시 쓴 뒤의 편집은 디스크의 글로 검사된다.
    // `seeds`는 액션마다의 제안 ID다. 적용할 때와 같은 씨앗으로 돌려야 뒤의 제안이 앞의 제안이 만든 항목을 찾는다.
    func refusal(_ actions: [any Action], seeds: [UUID?] = []) -> (index: Int, reason: String)? {
        guard let ctx = checkContext() else { return actions.isEmpty ? nil : (0, String(localized: .workspaceNoGist)) }
        for (i, action) in actions.enumerated() {
            do {
                try NewID.seeded(by: seeds.indices.contains(i) ? seeds[i] : nil) { try action.run(ctx) }
            } catch { return (i, ErrorReason(error).text) }
        }
        return nil
    }

    // 모두 적용의 검사다. 제안 수십 개를 dry run으로 돌리므로 main actor 밖에서 한다.
    func refusalOutside(_ actions: [any Action], seeds: [UUID?]) async -> (index: Int, reason: String)? {
        guard let ctx = checkContext() else { return actions.isEmpty ? nil : (0, String(localized: .workspaceNoGist)) }
        let checking = Ran(ctx: ctx, error: nil)
        return await Task.detached {
            for (i, action) in actions.enumerated() {
                do {
                    try NewID.seeded(by: seeds.indices.contains(i) ? seeds[i] : nil) { try action.run(checking.ctx) }
                } catch { return (i, ErrorReason(error).text) }
            }
            return nil
        }.value
    }

    func stagedRefusalOutside(_ actions: [any Action], seeds: [UUID?]) async -> (index: Int, reason: String)? {
        guard let gist else { return actions.isEmpty ? nil : (0, String(localized: .workspaceNoGist)) }
        let (device, now, calendar) = (device, now, calendar)
        return await Task.detached {
            Self.stagedRefusal(actions, seeds: seeds, gist: gist, device: device, now: now, calendar: calendar)
        }.value
    }

    nonisolated private static func stagedRefusal(
        _ actions: [any Action], seeds: [UUID?], gist: GISTStore, device: DeviceID, now: Date, calendar: Calendar
    ) -> (index: Int, reason: String)? {
        let copy: StagedFolder
        do { copy = try StagedFolder(copying: gist.url) } catch { return (0, ErrorReason(error).text) }
        defer { copy.remove() }
        return copy.run { () -> (index: Int, reason: String)? in
            let gist = GISTStore(url: copy.url)
            let ctx = ActionContext(gist: gist, device: device, now: now, calendar: calendar)
            for (i, action) in actions.enumerated() {
                // 백업과 가져오기는 폴더 밖에 쓰고, 사본은 그런 쓰기를 막는다. 그래서 dry run만 하고, 앞의 액션이 사본에 쓴 것을 읽는
                // 별도의 context에서 돌린다. 문제집을 만드는 액션도 dry run만 한다. 사본에서 실제로 돌리면 Tectonic 컴파일이
                // main actor를 몇 초 막고, 그림은 여기서 그릴 수 없다. 그래서 만든 문제집에 기대는 뒤의 제안은 이 검사를
                // 통과하지 못하고, 문제집을 먼저 적용한 뒤에 하나씩 적용해야 한다.
                let staged = ActionProposal.stages(type(of: action).command) && !(action is any CollectionMaking)
                do {
                    try NewID.seeded(by: seeds.indices.contains(i) ? seeds[i] : nil) {
                        if staged {
                            try action.run(ctx)
                        } else {
                            let dry = ActionContext(gist: gist, device: device, now: now, calendar: calendar, dryRun: true)
                            dry.drawsFigure = Self.drawsBeforeRunning
                            try action.run(dry)
                        }
                    }
                } catch { return (i, ErrorReason(error).text) }
            }
            return nil
        }
    }

    // 느린 읽기가 든 액션을 main actor 밖에서 dry run으로 돌려 본다. 쓰기는 부른 쪽이 main actor에서 `run`으로 한다. 밖에서
    // 쓰면 그사이 다른 액션이 저장한 파일을 덮는다.
    func wouldChange(_ action: some Action) async -> Bool {
        guard let gist else { return false }
        let (device, now, calendar) = (device, now, calendar)
        return await Task.detached {
            let ctx = ActionContext(gist: gist, device: device, now: now, calendar: calendar, dryRun: true)
            return (try? action.run(ctx)) != nil && !ctx.changes.isEmpty
        }.value
    }

    func can(_ action: some Action) -> Bool { refusal(action) == nil }

    func read<Q: Query>(_ query: Q) throws -> Q.Result {
        guard let ctx = checkContext() else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        return try query.read(ReadContext(ctx))
    }

    // 되돌릴 수 없는 변경 기록과 그 이유다. 문서를 JSON으로 바꿔 견주므로 그릴 때마다 부르지 않는다.
    func undoRefusals(_ entries: [HistoryEntry]) -> [UUID: String] { checkContext().map { ReadContext($0).refusals(of: entries) } ?? [:] }

    func values(of entry: HistoryEntry) -> [HistoryValue] { checkContext().map { entry.values(ReadContext($0)) } ?? [] }

    func confirmation<A: Action>(_ action: A) -> String? {
        guard A.spec.asks(action), let text = A.spec.confirm, let ctx = checkContext() else { return nil }
        return A.spec.render(text, action, ctx: ctx)
    }

    func summary<A: Action>(_ action: A) -> String {
        guard let ctx = checkContext() else { return A.spec.summary }
        return A.spec.render(A.spec.done, action, ctx: ctx)
    }

    // MARK: Writes (only from explicit user actions)

    // `automatic`은 사용자가 시키지 않고 앱이 스스로 하는 쓰기(계획 다시 놓기, 파일 등록, 편집기의 자동 저장)다. 변경 기록에
    // 남기지 않는다. 남기면 사용자가 바꾼 것이 그 사이에 묻힌다.
    @discardableResult
    func run(_ action: some Action, automatic: Bool = false) -> ActionContext? {
        do { return try runThrowing(action, automatic: automatic) } catch {
            report(error)
            return nil
        }
    }

    func runThrowing(_ action: some Action, proposal: ActionProposal? = nil, automatic: Bool = false) throws -> ActionContext {
        guard let gist else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let ctx = ActionContext(
            gist: gist, device: device, now: now, calendar: calendar,
            courses: Dictionary(courses.map { ($0.id, $0.store) }, uniquingKeysWith: { a, _ in a }))
        ctx.proposal = proposal
        ctx.unread = unread
        ctx.source = automatic ? nil : proposal == nil ? .app : .panel
        ctx.machine = Self.machine
        try ctx.refuseAppliedProposal()
        defer { show(ctx) }
        try Breadcrumbs.shared.during("action \(type(of: action))") {  // strings: data, breadcrumb
            try writes.run { try NewID.seeded(by: proposal?.id) { try ctx.perform(action) } }
        }
        return ctx
    }

    // 승인한 제안을 main actor 밖에서 실행한다. 쓰기는 `writes`로 화면의 쓰기와 줄을 서고, 결과는 끝난 뒤 main actor에서
    // 반영한다. 실패해도 그 전에 쓴 것은 반영한다(`runThrowing`의 `defer`와 같다).
    func runOutside(_ action: some Action, proposal: ActionProposal) async throws {
        guard let gist else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let (device, now, calendar, unread, writes) = (device, now, calendar, unread, writes)
        let stores = Dictionary(courses.map { ($0.id, $0.store) }, uniquingKeysWith: { a, _ in a })
        let machine = Self.machine
        let ran = await Task.detached { () -> Ran in
            let ctx = ActionContext(gist: gist, device: device, now: now, calendar: calendar, courses: stores)
            ctx.proposal = proposal
            ctx.unread = unread
            ctx.source = .panel
            ctx.machine = machine
            do {
                try writes.run {
                    try ctx.refuseAppliedProposal()
                    try NewID.seeded(by: proposal.id) { try ctx.perform(action) }
                }
                return Ran(ctx: ctx, error: nil)
            } catch {
                return Ran(ctx: ctx, error: error)
            }
        }.value
        show(ran.ctx)
        if let error = ran.error { throw error }
    }

    // 문제집을 만드는 액션(`booklet make`, `problem collect`)을 돌리기 전에 그 PDF를 빌드해, 빌드한 PDF를 받은 액션을 돌려준다.
    // 문제집 화면과 Claude 패널이 승인한 제안이 함께 쓴다. 그림은 WebKit이 비동기로 그리고 Tectonic 컴파일은 몇 초가 걸려서
    // 액션 안에서 하지 않는다. 액션 안에서 run loop를 돌려 기다리면 그사이 다른 main actor 작업이 실행 중인 액션에 끼어든다.
    // 그리지 못한 그림은 빼고 빌드하고, 어느 문제인지 알리는 글을 함께 돌려준다. 부르는 쪽이 그 글을 사용자에게 보인다.
    // 부른 Task가 취소되면 `CancellationError`를 던진다.
    func prebuilt<A: CollectionMaking>(_ action: A) async throws -> (action: A, undrawn: String?) {
        guard !action.isBuilt else { return (action, nil) }
        guard let reading = checkContext() else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let sketches = try action.sketches(reading)
        var pdfs: [Data?] = []
        for sketch in sketches {
            try Task.checkCancellation()
            pdfs.append(await drawsFigure(sketch.svg))
        }
        try Task.checkCancellation()
        let drawn = ProblemCollectionFiles.art(sketches, pdfs: pdfs)
        // 그리는 동안 다른 액션이 문서를 바꿨을 수 있으므로 빌드할 파일은 지금의 문서로 다시 정한다.
        guard let current = checkContext() else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let files = try action.files(current, art: drawn.art)
        let (now, calendar) = (now, calendar)
        let built = try await Task.detached { try files.build(at: now, calendar: calendar) }.value
        // 빌드는 임시 빌드 폴더에만 쓴다. 그사이 멈췄으면 PDF를 Study에 두는 액션을 돌리지 않게 여기서 그만둔다.
        try Task.checkCancellation()
        return (action.built(pdf: built.problems.path, solutionsPDF: built.solutions.path), drawn.undrawn)
    }

    // LaTeX 자료나 노트를 main actor 밖에서 컴파일해, 컴파일한 PDF를 받은 액션을 돌려준다(`TexBuilding`).
    func compiled<A: TexBuilding>(_ action: A) async throws -> A {
        guard !action.isBuilt else { return action }
        guard let ctx = checkContext() else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let source = try action.source(ctx)
        let (now, calendar) = (now, calendar)
        let pdf = try await Task.detached { try A.compile(source, at: now, calendar: calendar) }.value
        return action.built(pdf: pdf.path)
    }

    // 그 키의 일(`Jobs`)이 돌고 있으면 단추가 그릴 값을 돌려준다. 멈추기 단추를 보이기까지의 시간은 설정에서 읽는다.
    func job(_ key: Jobs.Key) -> JobRun? {
        guard let job = jobs.running[key] else { return nil }
        let jobs = jobs
        return JobRun(started: job.started, stopAfter: TimeInterval(settings.stopAfterSeconds), stopping: job.stopping) {
            jobs.cancel(key)
        }
    }

    func show(_ ctx: ActionContext) {
        refresher.wrote(ctx.changes.flatMap { [$0.path, $0.to].compactMap { $0 } })
        shown += 1
        dataRevision += 1
        if ctx.changes.contains(where: \.touchesNotes) { notesRevision += 1 }
        if ctx.changes.contains(where: \.touchesStudy) { studyRevision += 1 }
        if !ctx.logged.isEmpty {
            changeLog += ctx.logged.changeLines
            showHistory()
        }
        if ctx.needsReload {
            reload()
            return
        }
        var added: [UUID: [UUID]] = [:]
        for (id, doc) in ctx.savedCourses {
            guard let i = courses.firstIndex(where: { $0.id == id }) else { continue }
            let before = Set(courses[i].file.materials.map(\.id))
            added[id] = doc.model.materials.map(\.id).filter { !before.contains($0) }
            courses[i].document = doc
        }
        for id in ctx.loggedCourses {
            guard let course = course(id) else { continue }
            studyEvents[id] = Self.studyEvents(course.store)
        }
        for (id, materials) in added where !materials.isEmpty { extractNewSheets(materials, in: id) }
    }

    func perform(_ action: () throws -> Void) {
        do { try action() } catch { report(error) }
    }

    // 오류를 화면에 보일 문구로 바꾼다. 디스크 부족처럼 사용자가 고칠 일이 아닌 오류는 진단 보고에도 남긴다. 화면에는 원인만
    // 보이므로 도메인과 코드는 여기에만 남는다.
    func explain(_ error: any Error) -> String {
        let reason = ErrorReason(error)
        if reason.isFault { diagnostics.receive([diagnostic(reason, ErrorTrace(error), files: 0)]) }
        return reason.text
    }

    func report(_ error: any Error) { self.error = explain(error) }

    // 폴더는 앱이 앞으로 올 때마다 다시 읽는다. 같은 실패를 다시 알리면 디스크가 가득 찬 동안 같은 창이 거듭 뜨므로, 실패한
    // 파일이나 원인이 바뀌었을 때만 알린다. 진단 보고는 같은 원인과 코드마다 하나만 남기고 파일 수를 적는다.
    func report(reading failures: [FailureSummary.Item]) {
        let current = Set(failures)
        guard current != reportedFailures else { return }
        reportedFailures = current
        guard !failures.isEmpty else { return }
        error = ([String(localized: .workspaceUnreadableFiles(failures.count))] + FailureSummary.blocks(failures)).joined(separator: "\n\n")
        var order: [FailureSummary.Item] = []
        var files: [FailureSummary.Item: Int] = [:]
        for item in failures where item.reason.isFault {
            let key = FailureSummary.Item(name: "", reason: item.reason, trace: item.trace)
            if files[key] == nil { order.append(key) }
            files[key, default: 0] += 1
        }
        diagnostics.receive(order.map { diagnostic($0.reason, $0.trace, files: files[$0] ?? 0) })
    }

    private func diagnostic(_ reason: ErrorReason, _ trace: ErrorTrace, files: Int) -> DiagnosticRecord {
        .error(reason, trace: trace, files: files, appVersion: ReleaseNotes.appVersion.description, at: now)
    }
}

// 액션 컨텍스트는 Sendable이 아니다. main actor 밖의 Task가 만들거나 넘겨받아 혼자 쓰고 끝난 뒤 돌려주므로, 두 곳에서 함께
// 쓰는 일이 없다.
private struct Ran: @unchecked Sendable {
    let ctx: ActionContext
    let error: (any Error)?
}
