import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Observation

@MainActor @Observable
final class Workspace {
    private(set) var gist: GISTStore?
    private(set) var transcript = Transcript()
    private(set) var catalog = Catalog()
    // catalog.json을 읽지 못한 동안 목록을 저장하면 파일이 화면에 보이는 값으로 바뀐다.
    private(set) var catalogLoaded = true
    private(set) var settings = Settings()
    private(set) var courses: [LoadedCourse] = []
    // 공부 기록(풀이, 카드, 본 쪽, 계획 체크)만 과목마다 들고 있다. 화면이 그릴 때마다 로그 전체를 읽지 않기 위해서다.
    private(set) var studyEvents: [UUID: [LoggedEvent]] = [:]
    // `study(of:)`는 그릴 때마다 불리고 카드 파일을 단원마다 읽으므로, 입력이 그대로인 동안 같은 값을 돌려준다.
    @ObservationIgnored var studyCache: [UUID: (key: StudyKey, study: CourseStudy)] = [:]
    var error: String?
    var showsFirstRun = false
    var folderTrouble: FolderTrouble?
    @ObservationIgnored var folderWait: Task<Void, Never>?
    // 연결 설정과 API key는 관찰되지 않는 곳(UserDefaults, keychain)에 있으므로, 이 값을 올리지 않으면 `claudeReady`를 읽는
    // 뷰가 낡은 답을 유지한다.
    var claudeRevision = 0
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
    let extractor = ProblemExtractor()
    // 문제집에 넣을 그림(SVG)을 PDF 한 쪽으로 그린다. 그리지 못하면 nil이다. 테스트는 WebKit 없이 그리는 것으로 바꾼다.
    @ObservationIgnored var drawsFigure: @MainActor (String) async -> Data? = { try? await FigurePDF.render($0) }
    var releaseNotes = ReleaseNotes()
    var lms = LMSConnection()
    var diagnostics = DiagnosticLog()
    @ObservationIgnored private var watcher: GISTWatcher?
    @ObservationIgnored private var lastOwnWrite = Date.distantPast
    @ObservationIgnored private var pendingReload: Task<Void, Never>?

    let device = LocalDevice.id()
    var calendar = Calendar.current
    var pinnedNow: Date?
    var now: Date { pinnedNow ?? .now }
    let clock = LiveClock()
    // 모든 페이지가 그릴 때 읽는 `now`와 분리해야 그 페이지들이 분마다 다시 그려지지 않는다.
    var liveNow: Date { pinnedNow ?? clock.now }

    static let bookmarkKey = "folio.gistBookmark"
    static let pathKey = "folio.gistPath"
    nonisolated static let environmentKey = "FOLIO_GIST"

    init() {
        // 테스트 host와 Xcode 미리보기는 저장된 폴더를 열면 안 된다. 그 폴더는 실제 GIST 폴더다.
        let env = ProcessInfo.processInfo.environment
        if LocalFolders.isIsolated(env) { return }
        // MetricKit은 한 번 보낸 보고를 다시 보내지 않는다. 픽스처로 돌린 앱이 받으면 사용자의 보고가 임시 폴더로 사라진다.
        if env[Self.environmentKey] == nil { diagnostics.start() }
        if let path = env[Self.environmentKey] {
            open(URL(filePath: path, directoryHint: .isDirectory), remember: false)
        } else if UserDefaults.standard.data(forKey: Self.bookmarkKey) != nil {
            openRemembered()
        } else {
            showsFirstRun = true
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
            if remember, let data = try? url.bookmarkData() {
                UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            }
            UserDefaults.standard.set(url.path(percentEncoded: false), forKey: Self.pathKey)
        }
        folderTrouble = nil
        folderWait?.cancel()
        gist = GISTStore(url: url)
        watcher?.stop()
        watcher = GISTWatcher(url: url) { [weak self] in Task { @MainActor in self?.changedOutside() } }
        reload()
    }

    // iCloud 동기화는 많은 파일을 건드리므로 한 묶음마다 한 번만 다시 읽는다. 앱 자신의 쓰기도 presenter로 돌아오지만 이미
    // 보이고 있으므로 건너뛴다.
    private func changedOutside() {
        guard Date.now.timeIntervalSince(lastOwnWrite) > 2 else { return }
        pendingReload?.cancel()
        pendingReload = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            reload()
        }
    }

    // 파일마다 따로 읽는다. 실패한 파일은 전에 보이던 값을 유지하고 보고된다. 그렇지 않으면 모든 과목이 사라지거나, 빈
    // 파일로 대신 읽혀 다음 저장이 실제 파일을 덮어쓴다.
    func reload() {
        guard let gist else { return }
        var problems: [String] = []
        func attempt<T>(_ name: String, _ read: () throws -> T) -> T? {
            do { return try read() } catch { problems.append("\(name): \(error)"); return nil }
        }
        func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

        transcript =
            attempt("transcript.json") { exists(gist.transcriptURL) ? try gist.loadTranscript().model : Transcript() } ?? transcript
        let loadedCatalog = attempt("catalog.json") { exists(gist.catalogURL) ? try gist.loadCatalog().model : Catalog() }
        catalog = loadedCatalog ?? catalog
        catalogLoaded = loadedCatalog != nil
        settings = attempt("settings.json") { try gist.loadSettings().model } ?? settings

        let stores = attempt(String(localized: .workspaceCourseFolders)) { try gist.courseStores() } ?? []
        var seen = Set<UUID>()
        courses = stores.compactMap { store in
            // folio:not-an-action iCloud conflict copies are merged by item ID before the course is read
            _ = attempt(store.url.lastPathComponent) { try store.resolveConflicts() }
            guard let course = attempt(store.url.lastPathComponent, { LoadedCourse(store: store, document: try store.load()) }) else {
                return nil
            }
            guard seen.insert(course.id).inserted else {
                problems.append(String(localized: .workspaceDuplicateCourseId(store.url.lastPathComponent)))
                return nil
            }
            return course
        }

        studyEvents = Dictionary(keepingFirst: courses.map { c in (c.id, Self.studyEvents(c.store)) })

        if !problems.isEmpty { error = String(localized: .workspaceUnreadableFiles) + "\n" + problems.joined(separator: "\n") }
        notesRevision += 1
        studyRevision += 1
        dataRevision += 1
        recoverRecordings()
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
        ctx.drawsFigure = Self.drawsBeforeRunning
        return ctx
    }

    // 검사에서는 앱을 그림을 그릴 수 있는 곳으로 본다. 앱은 문제집을 만드는 액션을 돌리기 전에 그림을 그려 빌드한 PDF를
    // 넘기기 때문이다(`prebuilt`). 이것이 없으면 그림이 든 문제집의 검사가 그릴 수 없다는 이유로 막힌다. dry run은 그리지
    // 않으므로 불리지 않고, 실제 실행의 컨텍스트(`runThrowing`)에는 넣지 않는다. 빌드하지 않은 액션을 그대로 돌리면 액션이
    // 그릴 수 없다고 거절한다.
    nonisolated private static func drawsBeforeRunning(_ svg: String) -> Data? { nil }

    func refusal(_ action: some Action) -> String? {
        guard let ctx = checkContext() else { return String(localized: .workspaceNoGist) }
        do {
            try action.run(ctx)
            return nil
        } catch {
            return "\(error)"
        }
    }

    // 같은 dry run을 함께 쓰므로 각 액션은 앞의 액션이 남긴 course.json으로 검사된다. 노트의 글은 이어지지 않는다. dry run은
    // 파일을 쓰지 않으므로, 같은 노트를 다시 쓴 뒤의 편집은 디스크의 글로 검사된다.
    func refusal(_ actions: [any Action]) -> (index: Int, reason: String)? {
        guard let ctx = checkContext() else { return actions.isEmpty ? nil : (0, String(localized: .workspaceNoGist)) }
        for (i, action) in actions.enumerated() {
            do { try action.run(ctx) } catch { return (i, "\(error)") }
        }
        return nil
    }

    func stagedRefusal(_ actions: [any Action]) -> (index: Int, reason: String)? {
        guard let gist else { return actions.isEmpty ? nil : (0, String(localized: .workspaceNoGist)) }
        let copy: StagedFolder
        do { copy = try StagedFolder(copying: gist.url) } catch { return (0, "\(error)") }
        defer { copy.remove() }
        let (device, now, calendar) = (device, now, calendar)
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
                    if staged {
                        try action.run(ctx)
                    } else {
                        let dry = ActionContext(gist: gist, device: device, now: now, calendar: calendar, dryRun: true)
                        dry.drawsFigure = Self.drawsBeforeRunning
                        try action.run(dry)
                    }
                } catch { return (i, "\(error)") }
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

    func confirmation<A: Action>(_ action: A) -> String? {
        guard A.spec.asks(action), let text = A.spec.confirm, let ctx = checkContext() else { return nil }
        return A.spec.render(text, action, ctx: ctx)
    }

    func summary<A: Action>(_ action: A) -> String {
        guard let ctx = checkContext() else { return A.spec.summary }
        return A.spec.render(A.spec.done, action, ctx: ctx)
    }

    // MARK: Writes (only from explicit user actions)

    @discardableResult
    func run(_ action: some Action) -> ActionContext? {
        do { return try runThrowing(action) } catch {
            self.error = "\(error)"
            return nil
        }
    }

    func runThrowing(_ action: some Action, proposal: ActionProposal? = nil) throws -> ActionContext {
        guard let gist else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let ctx = ActionContext(
            gist: gist, device: device, now: now, calendar: calendar,
            courses: Dictionary(courses.map { ($0.id, $0.store) }, uniquingKeysWith: { a, _ in a }))
        ctx.proposal = proposal
        try ctx.refuseAppliedProposal()
        defer { show(ctx) }
        try action.run(ctx)
        return ctx
    }

    // 문제집을 만드는 액션(`booklet make`, `problem collect`)을 돌리기 전에 그 PDF를 빌드해, 빌드한 PDF를 받은 액션을 돌려준다.
    // 문제집 화면과 Claude 패널이 승인한 제안이 함께 쓴다. 그림은 WebKit이 비동기로 그리고 Tectonic 컴파일은 몇 초가 걸려서
    // 액션 안에서 하지 않는다. 액션 안에서 run loop를 돌려 기다리면 그사이 다른 main actor 작업이 실행 중인 액션에 끼어든다.
    // 그리지 못한 그림은 빼고 빌드하고, 어느 문제인지 알리는 글을 함께 돌려준다. 부르는 쪽이 그 글을 사용자에게 보인다.
    func prebuilt<A: CollectionMaking>(_ action: A) async throws -> (action: A, undrawn: String?) {
        guard !action.isBuilt else { return (action, nil) }
        guard let reading = checkContext() else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let sketches = try action.sketches(reading)
        var pdfs: [Data?] = []
        for sketch in sketches { pdfs.append(await drawsFigure(sketch.svg)) }
        let drawn = ProblemCollectionFiles.art(sketches, pdfs: pdfs)
        // 그리는 동안 다른 액션이 문서를 바꿨을 수 있으므로 빌드할 파일은 지금의 문서로 다시 정한다.
        guard let current = checkContext() else { throw ActionError.notFound(String(localized: .workspaceNoGist)) }
        let files = try action.files(current, art: drawn.art)
        let (now, calendar) = (now, calendar)
        let built = try await Task.detached { try files.build(at: now, calendar: calendar) }.value
        return (action.built(pdf: built.problems.path, solutionsPDF: built.solutions.path), drawn.undrawn)
    }

    func show(_ ctx: ActionContext) {
        lastOwnWrite = .now
        dataRevision += 1
        if ctx.changes.contains(where: \.touchesNotes) { notesRevision += 1 }
        if ctx.changes.contains(where: \.touchesStudy) { studyRevision += 1 }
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
        lastOwnWrite = .now
        do { try action() } catch { self.error = "\(error)" }
    }
}
