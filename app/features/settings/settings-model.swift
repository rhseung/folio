import FolioAI
import FolioCore
import FolioDomain
import FolioMarkdown
import FolioStorage
import Foundation
import Observation

#if os(macOS)
import AppKit
#endif

@MainActor @Observable
final class SettingsModel {
    let workspace: Workspace
    var settings = FolioDomain.Settings() { didSet { json = settings.json } }
    // 선언으로 그린 행이 값을 읽을 때마다 설정 전체를 다시 인코딩하지 않도록 한 번만 만든다.
    private(set) var json = FolioDomain.Settings().json
    // 사본을 workspace에서 채우기 전에 저장하면 기본값이 실제 파일을 덮어쓴다.
    private var loaded = false

    var apiKey = ""
    // 테스트 host와 미리보기는 이 Mac의 키를 읽지 않는다. 화면 확인 그림에 실제 키의 끝자리가 찍히기 때문이다.
    var keyHint = LocalFolders.isIsolated() ? nil : SettingsModel.hint(of: APIKeyStore.read())
    var replacingKey = false
    // 키 칸 아래에 보이는 안내다. 다른 칸에 넣어야 할 키를 넣었을 때 알린다.
    private(set) var keyNote: String?
    var adminKey = ""
    var adminHint = LocalFolders.isIsolated() ? nil : SettingsModel.hint(of: AdminKeyStore.read())
    var replacingAdminKey = false
    private(set) var adminNote: String?
    private(set) var tab: AppLink.SettingsPage

    init(workspace: Workspace, tab: AppLink.SettingsPage = .general) {
        self.workspace = workspace
        self.tab = tab
    }

    func follow(_ link: AppLink) {
        guard link.kind == .settings, let page = link.settingsPage else { return }
        tab = page
    }

    func load() {
        settings = workspace.settings
        loaded = true
        markKeyConnected()
    }

    // 다른 기기의 저장이 오면 그 값에서 다시 시작한다. 그러지 않으면 다음 저장이 그 변경을 되돌린다.
    func reloaded(_ new: FolioDomain.Settings) { settings = new }

    func saveAfterPause() async {
        guard loaded else { return }
        try? await Task.sleep(for: SavePause.delay)
        guard !Task.isCancelled else { return }
        saveNow()
    }

    func saveNow() {
        if loaded, settings != workspace.settings { workspace.saveSettings(settings) }
    }

    // 빌드 번호(커밋 수)는 빌드만 알므로 FolioVersion이 아니라 Info.plist에서 읽는다.
    var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return String(
            localized: .settingsVersionBuild(
                info["CFBundleShortVersionString"] as? String ?? "?", info["CFBundleVersion"] as? String ?? "?"))
    }

    // TestFlight 앱을 연다. 내부 테스트 빌드는 그 앱이 자동으로 받으므로 앱 안에 업데이트 확인 단추를 두지 않는다.
    static let testFlight = URL(string: "itms-beta://")!  // strings: data, URL scheme

    #if os(macOS)
    private(set) var cli = CLIInstall.here()

    func refreshCLI() { cli = CLIInstall.here() }

    var cliStatus: String {
        switch cli.state {
        case .unavailable: String(localized: .settingsCliUnavailable)
        case .missing: String(localized: .settingsCliMissing)
        case .current(let version): String(localized: .settingsCliCurrent(version))
        case .behind(let installed, let app): String(localized: .settingsCliBehind(installed, app))
        }
    }

    var offersCLIInstall: Bool {
        switch cli.state {
        case .missing, .behind: true
        case .unavailable, .current: false
        }
    }

    // Terminal은 샌드박스 앱이 열게 한 셸 스크립트를 거부하므로("특정 문서 또는 URL을 열 수 없습니다") 문서 없이 띄우고,
    // 사용자가 복사한 명령을 붙여 넣게 한다.
    func copyCLICommandAndOpenTerminal() {
        copyCLICommand()
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: CLIInstall.terminal) else { return }
        NSWorkspace.shared.openApplication(at: terminal, configuration: NSWorkspace.OpenConfiguration())
    }

    func copyCLICommand() {
        guard let command = cli.command else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
    }
    #endif

    var folderPath: String {
        guard let url = workspace.gist?.url else { return String(localized: .settingsNone) }
        // 컨테이너의 경로는 iPad와 iPhone에서 앱 샌드박스 안의 긴 경로라, Files와 Finder에 보이는 이름으로 적는다.
        return CloudContainer.contains(url) ? String(localized: .settingsCloudFolder) : (url.path as NSString).abbreviatingWithTildeInPath
    }

    // 컨테이너에 GIST 폴더가 있는 동안은 다음 실행이 다시 컨테이너를 열므로, 다른 폴더를 골라도 남지 않는다.
    var canPickFolder: Bool { workspace.gist.map { !CloudContainer.contains($0.url) } ?? true }

    // MARK: Declared rows

    func value(_ item: SettingItem) -> JSONValue { item.current(in: json) }

    func set(_ item: SettingItem, _ value: JSONValue) {
        // 컨트롤이 같은 값을 다시 써도 `settings`를 바꾸면 화면이 다시 그려지고 저장이 예약되므로, 바뀐 값만 넣는다.
        if let new = item.writing(value, into: settings), new != settings { settings = new }
    }

    func text(of item: SettingItem) -> String {
        if case .string(let s) = value(item) { s } else { "" }
    }

    func detail(of item: SettingItem) -> String? { nil }

    // MARK: Models

    var modelOptions: [ModelOption] { workspace.modelOptions(settings.modelChoices) }
    var effortLevels: [(value: Effort, label: String)] { Effort.allCases.map { ($0, $0.label) } }
    var taskGroups: [(group: ModelTaskGroup, tasks: [ClaudeTask])] { ModelTaskGroup.allCases.map { ($0, $0.tasks) } }

    // 따로 고르지 않은 작업이 쓰는 모델이다. 앱은 모델을 대신 정하지 않으므로 고르기 전에는 비어 있다.
    var defaultModel: String {
        get { settings.defaultModel ?? "" }
        set { settings.defaultModel = newValue.isEmpty ? nil : newValue }
    }

    // 작업 줄에 보이는 모델이다. 고르지 않은 작업은 기본 모델을 보인다.
    func shownModel(_ task: ClaudeTask) -> String { settings.modelID(for: task) ?? "" }

    // 기본 모델과 같은 모델을 고르면 그 작업의 고르기를 지워, 기본 모델을 바꿀 때 함께 따라가게 한다.
    func chooseModel(_ id: String, for task: ClaudeTask) {
        var chosen = taskModel(task)
        chosen.model = id.isEmpty || id == defaultModel ? nil : id
        choose(chosen, for: task)
    }

    func taskModel(_ task: ClaudeTask) -> TaskModel { settings.model(for: task) }

    // 모델을 바꾸면 고른 effort가 새 모델에 없을 수 있다. 그때는 가까운 단계로 옮긴다.
    func choose(_ chosen: TaskModel, for task: ClaudeTask) {
        var chosen = chosen
        let id = chosen.model ?? settings.defaultModel
        if let info = workspace.claudeModels.first(where: { $0.id == id }) { chosen.effort = info.effort(nearest: chosen.effort) }
        guard settings.model(for: task) != chosen else { return }
        settings.models[task.rawValue] = chosen
    }

    // MARK: Class start

    var classStartItems: Set<ClassStartSettings.Item> {
        get { Set(ClassStartSettings.Item.allCases.filter { isOn($0) }) }
        set { for item in ClassStartSettings.Item.allCases { setOn(newValue.contains(item), item) } }
    }

    @ObservationIgnored private var keptRecording = ClassStartSettings.Recording.start
    @ObservationIgnored private var keptRoughNote = ClassStartSettings.RoughNote.create

    func isOn(_ item: ClassStartSettings.Item) -> Bool { settings.classStart.isOn(item) }

    func setOn(_ on: Bool, _ item: ClassStartSettings.Item) {
        guard on != isOn(item) else { return }
        switch item {
        case .recording:
            if !on { keptRecording = settings.classStart.recording }
            settings.classStart.recording = on ? keptRecording : .off
        case .roughNote:
            if !on { keptRoughNote = settings.classStart.roughNote }
            settings.classStart.roughNote = on ? keptRoughNote : .off
        case .lecture:
            settings.classStart.lecture = on ? .open : .off
        }
    }

    var startsSomething: Bool { !classStartItems.isEmpty }
    var opensPages: Bool { isOn(.roughNote) || isOn(.lecture) }

    var referenceClass: StartingClass? {
        let courses = workspace.currentCourses.map { ClassStart.Course(file: $0.file, term: workspace.semester(of: $0.file.course)) }
        return ClassStart.next(courses, settings: settings, now: workspace.liveNow, calendar: workspace.calendar)
    }

    var recordingSpanTimes: String? {
        guard let c = referenceClass else { return nil }
        let start = ClassStart.recordingStart(c, settings: settings.classStart)
        let stop = ClassStart.recordingStop(c, settings: settings.classStart)
        return String(
            localized: .settingsClassStartSpanTimes(
                Self.clock(start), stop.map(Self.clock) ?? String(localized: .settingsClassStartManualStop)))
    }

    var referenceTitle: String {
        referenceClass.flatMap { c in workspace.currentCourses.first { $0.id == c.courseId }?.title }
            ?? String(localized: .settingsPreviewClass)
    }

    static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    var classStartCourses: [LoadedCourse] { workspace.currentCourses }

    func follows(_ item: ClassStartSettings.Item, course: UUID) -> Bool { !settings.classStart.off(for: course).contains(item) }

    func setFollows(_ follows: Bool, _ item: ClassStartSettings.Item, course: UUID) {
        var off = settings.classStart.off(for: course)
        if follows { off.remove(item) } else { off.insert(item) }
        settings.classStart.setOff(off, for: course)
    }

    func exceptionLabel(_ course: UUID) -> String {
        let off = ClassStartSettings.Item.allCases.filter(settings.classStart.off(for: course).contains)
        if off.isEmpty { return String(localized: .settingsClassStartFollows) }
        if off.count == ClassStartSettings.Item.allCases.count { return String(localized: .settingsClassStartAllOff) }
        return String(localized: .settingsClassStartSomeOff(off.map(\.label).joined(separator: ", ")))
    }

    // MARK: Pane layouts

    var classStartPresets: [PanePreset] { settings.presets.filter(\.opensClass) }

    var classStartPreset: String {
        get { settings.classStartPreset.id }
        set { settings.classStart.preset = newValue == PanePreset.inClass.id ? nil : newValue }
    }

    func summary(of preset: PanePreset) -> String {
        preset.slots.map { slot in
            switch slot {
            case .role(let role): role.label
            case .link(let link): workspace.name(of: link) ?? link.string
            }
        }
        .joined(separator: ", ")
    }

    func rename(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let i = settings.panePresets.firstIndex(where: { $0.id == id }) else { return }
        settings.panePresets[i].name = name
    }

    func canMove(_ id: String, by offset: Int) -> Bool {
        settings.panePresets.firstIndex { $0.id == id }.map { settings.panePresets.indices.contains($0 + offset) } ?? false
    }

    func move(_ id: String, by offset: Int) {
        guard canMove(id, by: offset), let i = settings.panePresets.firstIndex(where: { $0.id == id }) else { return }
        settings.panePresets.swapAt(i, i + offset)
    }

    func delete(_ id: String) {
        settings.panePresets.removeAll { $0.id == id }
        if settings.classStart.preset == id { settings.classStart.preset = nil }
    }

    // MARK: Callouts

    var newCallout = ""

    var callouts: CalloutTable { CalloutTable(settings) }
    var customCallouts: [CalloutKind] { callouts.kinds.filter { !$0.isDefault } }
    var defaultCallouts: [CalloutKind] { callouts.kinds.filter(\.isDefault) }

    func changed(_ kind: CalloutKind) -> Bool { kind.isDefault && settings.callouts?.contains { $0.name == kind.name } == true }

    // 기본 종류와 같아진 종류는 설정에서 빼서, 기본 종류가 앱과 함께 바뀌면 따라가게 한다.
    func setCallout(_ kind: CalloutKind) {
        var list = settings.callouts ?? []
        let stored = NoteCallout(name: kind.name, tone: kind.tone.rawValue, numbered: kind.numbered, provable: kind.provable)
        let same = CalloutKind.defaults.contains { $0 == kind }
        if let i = list.firstIndex(where: { $0.name == kind.name }) {
            if same { list.remove(at: i) } else { list[i] = stored }
        } else if !same {
            list.append(stored)
        }
        settings.callouts = list.isEmpty ? nil : list
    }

    func removeCallout(_ name: String) {
        let list = (settings.callouts ?? []).filter { $0.name != name }
        settings.callouts = list.isEmpty ? nil : list
    }

    var newCalloutName: String { newCallout.trimmingCharacters(in: .whitespaces).lowercased() }
    var canAddCallout: Bool { CalloutKind.allows(newCalloutName) && callouts[newCalloutName] == nil }

    func addCallout() {
        guard canAddCallout else { return }
        setCallout(CalloutKind(newCalloutName, .neutral))
        newCallout = ""
    }

    // MARK: Backup

    #if os(macOS)
    static let archiveLimit = 12

    var archives: [BackupStore.Archive] = []
    var backingUp = false

    var shownArchives: [BackupStore.Archive] { Array(archives.prefix(Self.archiveLimit)) }

    var lastBackup: String { archives.first.map { "\($0.day)" } ?? String(localized: .settingsNone) }

    var backupFolder: String {
        let path = (settings.backup.folder as NSString).abbreviatingWithTildeInPath
        return workspace.backupFolderNeedsPick ? String(localized: .settingsBackupFolderNeedsPick(path)) : path
    }

    var restoreOptions: [SelectOption<UUID>] {
        workspace.semesters.flatMap { s in workspace.courses(in: s).map { SelectOption(id: $0.id, label: $0.title, section: s.title) } }
    }

    func refreshArchives() { archives = workspace.backupStore?.archives() ?? [] }

    func backUpNow() async {
        backingUp = true
        await workspace.backUpNow()
        backingUp = false
        refreshArchives()
    }

    // GIST 폴더 안의 백업은 자기 자신 안에 백업되고 모든 기기로 동기화된다.
    func pickBackupFolder(_ url: URL) {
        if let gist = workspace.gist, (url.standardizedFileURL.path + "/").hasPrefix(gist.url.standardizedFileURL.path + "/") {
            workspace.error = String(localized: .settingsBackupInsideGist)
        } else {
            workspace.rememberBackupFolder(url)
            settings.backup.folder = url.path
        }
    }

    func restore(_ course: UUID, from archive: BackupStore.Archive) async -> URL? {
        await workspace.restore(course, from: archive)
    }
    #endif

    // MARK: Claude

    var keySaved: Bool { keyHint != nil }

    var keyDetail: String? {
        if let keyNote { return keyNote }
        guard !keySaved else { return nil }
        return String(localized: settings.keyConnected ? .settingsApiKeyElsewhere : .settingsApiKeyMissing)
    }

    // 이 표시가 생기기 전에 키를 넣은 기기는 저장할 일이 없으므로, 설정을 열 때도 적는다.
    private func markKeyConnected() {
        guard loaded, keySaved, !settings.keyConnected else { return }
        settings.keyConnected = true
        saveNow()
    }

    // 목록을 읽지 못한 모델은 막지 않는다. 받지 않는 단계는 요청을 만들 때 가까운 단계로 바뀐다.
    func accepts(_ effort: Effort, for task: ClaudeTask) -> Bool {
        workspace.claudeModels.first { $0.id == settings.modelID(for: task) }?.efforts.contains(effort) ?? true
    }

    func loadModels() async { await workspace.loadModels() }

    func saveKey() {
        guard !apiKey.isEmpty else { return }
        // 관리자 키는 Claude를 부르지 못한다. 넣어 두면 모든 요청이 인증 오류로 끝난다.
        guard !AdminKeyStore.isAdminKey(apiKey) else {
            keyNote = String(localized: .settingsApiKeyIsAdmin)
            return
        }
        keyNote = nil
        workspace.perform {
            // folio:not-an-action the API key goes to the keychain
            try APIKeyStore.save(self.apiKey)
            self.keyHint = Self.hint(of: self.apiKey)
            self.apiKey = ""
            self.replacingKey = false
            self.workspace.claudeRevision += 1
            self.markKeyConnected()
        }
    }

    func saveAdminKey() {
        guard !adminKey.isEmpty else { return }
        guard AdminKeyStore.isAdminKey(adminKey) else {
            adminNote = String(localized: .settingsAdminKeyWrong)
            return
        }
        storeAdminKey(adminKey)
    }

    func removeAdminKey() { storeAdminKey("") }

    private func storeAdminKey(_ key: String) {
        adminNote = nil
        workspace.perform {
            // folio:not-an-action the admin key goes to the keychain
            try AdminKeyStore.save(key)
            self.adminHint = Self.hint(of: key)
            self.adminKey = ""
            self.replacingAdminKey = false
            self.workspace.claudeRevision += 1
        }
    }

    static func hint(of key: String?) -> String? {
        guard let key, !key.isEmpty else { return nil }
        return "sk-ant-…" + key.suffix(4)
    }
}

extension ClassStartSettings.Item {
    var label: String {
        switch self {
        case .recording: String(localized: .settingsClassStartRecording)
        case .roughNote: String(localized: .settingsClassStartRoughNote)
        case .lecture: String(localized: .settingsClassStartLecture)
        }
    }

    var symbol: String {
        switch self {
        case .recording: "waveform"
        case .roughNote: "doc.text"
        case .lecture: "rectangle.on.rectangle"
        }
    }
}
