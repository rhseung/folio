import FolioAI
import FolioActions
import FolioCore
import FolioDomain
import FolioMarkdown
import FolioStorage
import Foundation
import Observation
import Synchronization
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor @Observable
final class ClaudeModel {
    let workspace: Workspace
    var chats: [StoredDocument<Chat>] = []
    var chatID: UUID?
    var notes: [NoteFile] = []
    var openNoteItem: ContextItem?
    var alsoOpenItems: [ContextItem] = []
    var panes: ContextItem?
    var added: [ContextItem] = []
    // 화면에서 지금 고른 글이다. 고른 것이 바뀌면 따라 바뀌고, 풀면 사라진다.
    private(set) var selection: ContextItem?
    var removed: Set<String> = []
    var sending = false
    var status: String?
    var failed: String?
    var partial: String?
    var tool: String?
    var toolInput = ""
    // 이 답이 지금까지 쓴 토큰과 그 상한이다. 답하는 동안에만 있다.
    var spent: Int?
    var cap = 0
    // 상한에 닿아 더 쓸지 묻는 중이면 그때까지 쓴 토큰이다.
    private(set) var overCap: Int?
    @ObservationIgnored private var capAnswer: CheckedContinuation<Bool, Never>?
    var stopped = false
    // 답하는 도중에 대화를 바꾸면 그 답이 다른 대화 아래에 보이면 안 된다.
    var answering: UUID?
    var openNote: UUID?
    private var answer: Task<Void, Never>?
    private let client: ((LoadedCourse?) -> ClaudeClient)?
    var confirming: PendingProposal?
    // 적용하는 중인 제안이다. 문제집을 만드는 제안은 승인한 뒤 화면 밖에서 그림을 그리고 빌드하느라 몇 초가 걸린다. 그동안 그
    // 제안과 그 뒤에서 차례를 기다리는 제안은 단추 대신 진행 중임을 보이고, 다시 적용하거나 거절할 수 없다.
    private(set) var applying: Set<ProposalRef> = []
    @ObservationIgnored private(set) var applyTask: Task<Void, Never>?
    // 쓰던 글은 대화마다 따로 둔다. 새 대화의 글은 `nil` 아래에 있다.
    private var drafts: [UUID?: String] = [:]
    // 아직 보내지 않은 새 대화에 고른 모델이다. 첫 질문을 보낼 때 대화 파일에 남는다.
    private var newChatModel: String?

    var draft: String {
        get { drafts[chatID, default: ""] }
        set { drafts[chatID] = newValue }
    }

    // 고치는 중인 질문이다. 보내면 그 질문부터 뒤를 새 질문과 답으로 바꾼다.
    private(set) var editing: UUID?
    // 고치거나 다시 받다가 실패하면 원래 대화를 되돌리므로 `failed`에 둘 질문이 없다. 오류라는 것만 남긴다.
    private var errored = false
    private var shownContext: Set<UUID> = []
    private var openChanges = false
    // 대화 이름을 바꾸는 중이면 쓰고 있는 이름이다.
    var renaming: String?
    var removing = false
    // 맥락에 더할 것을 고르는 목록이 열려 있는지다. 입력 칸에 `@`를 치면 연다.
    var adding = false
    // 대화를 접고 입력 칸만 남긴다. 패널이 가린 본문을 보면서 계속 쓸 때 쓴다.
    var compact = false
    private var pasted = 0
    let voice = VoiceInput()
    // 음성 입력을 시작할 때 입력 칸에 있던 글이다. 받아쓴 글은 그 뒤에 이어 붙인다.
    private var spokenAfter: String?
    // 받아쓴 글로 마지막에 채운 입력 칸의 글이다.
    private var spokenDraft: String?

    struct PendingProposal: Identifiable {
        var message: UUID
        var index: Int?
        var question: String
        var id: String { "\(message)/\(index.map(String.init) ?? "all")" }
    }

    init(workspace: Workspace, client: ((LoadedCourse?) -> ClaudeClient)? = nil) {
        self.workspace = workspace
        self.client = client
    }

    var hasKey: Bool { client != nil || workspace.claudeReady }

    var setupDetail: String {
        String(localized: workspace.settings.keyConnected ? .claudeSetupDetailElsewhere : .claudeSetupDetail)
    }

    var progress: String {
        tool.map { Self.toolLabel($0, input: toolInput) } ?? String(localized: partial == nil ? .claudeWaiting : .claudeWriting)
    }

    var statusIsError: Bool { (failed != nil || errored) && !stopped }

    var chat: Chat? { current?.model }

    private var current: StoredDocument<Chat>? { chatID.flatMap(document) }

    private func document(_ chat: UUID) -> StoredDocument<Chat>? {
        guard var doc = chats.first(where: { $0.model.id == chat }) else { return nil }
        doc.model = doc.model.markingApplied(Set(workspace.courses.flatMap { $0.file.appliedProposals ?? [] }))
        return doc
    }

    // 과목이 없으면 과목 밖 대화다. 과목 요약 대신 이번 학기 과목 목록과 오늘 할 일을 싣는다.
    func built(_ course: LoadedCourse?) -> BuiltContext {
        let picked = (selection.map { [$0] } ?? []) + added
        let items =
            if let course {
                ContextBuilder.chatItems(
                    course: course.file, rules: workspace.settings.noteRules, panes: panes, openNote: openNoteItem,
                    alsoOpen: alsoOpenItems, added: picked, removed: removed, now: .now)
            } else {
                ContextBuilder.generalItems(
                    courses: workspace.currentCourses.map(\.file), settings: workspace.settings, panes: panes, added: picked,
                    removed: removed, now: .now)
            }
        return ContextBuilder.build(items, budgetTokens: ContextBuilder.chatBudgetTokens)
    }

    // 과목 대화는 그 과목 폴더에, 과목 밖 대화는 GIST 폴더의 `.folio/chats`에 있다.
    private func folder(_ course: LoadedCourse?) -> ChatFolder? { course?.store.chatFolder ?? workspace.gist?.chatFolder }

    func tokens(_ built: BuiltContext) -> String {
        String(localized: .claudeContextTokens(built.included.map(ContextBuilder.estimate).reduce(0, +).formatted()))
    }

    func droppedCount(_ built: BuiltContext) -> String? {
        built.dropped.isEmpty ? nil : String(localized: .claudeContextDroppedCount(built.dropped.count))
    }

    var chatOptions: [SelectOption<UUID?>] {
        let waiting = Dictionary(waitingChats.map { ($0.id, $0.count) }, uniquingKeysWith: { a, _ in a })
        return [SelectOption(id: UUID?.none, label: String(localized: .claudeNewChat))]
            + chats.map { chat in
                SelectOption(
                    id: Optional(chat.model.id), label: chat.model.title,
                    badge: waiting[chat.model.id].map { String(localized: .claudeWaitingCount($0)) })
            }
    }

    func select(_ id: UUID?) {
        chatID = id
        status = nil
        failed = nil
        errored = false
        editing = nil
        stopped = false
    }

    func materials(_ course: LoadedCourse?) -> [Material] {
        guard let course else { return [] }
        let readable = course.file.materials.filter {
            !$0.isFolder && [.classified, .unclassified].contains($0.status) && CourseStore.canReadContext($0.path)
        }
        return MaterialRole.allCases.flatMap { role in readable.filter { $0.status == .classified && $0.role == role } }
            + readable.filter { $0.status != .classified || $0.role == nil }
    }

    func addOptions(_ course: LoadedCourse?) -> [SelectOption<UUID>] {
        notes.compactMap { n in n.meta.id.map { SelectOption(id: $0, label: n.title, section: String(localized: .claudeAddNotes)) } }
            + materials(course).map { m in
                SelectOption(
                    id: m.id, label: (m.path as NSString).lastPathComponent, detail: m.path,
                    section: m.status == .classified
                        ? m.role?.label ?? String(localized: .claudeAddMaterials) : String(localized: .claudeAddUnclassified),
                    isFile: true)
            }
    }

    // MARK: Loading

    // 패널을 열 때마다 불린다. 고른 대화는 그대로 두므로 처음 열면 새 대화이고, 닫았다 열면 하던 대화다.
    // 대화 파일은 main actor 밖에서 읽는다. 과목 하나에 수백 KB이고, main actor에서 읽으면 그동안 창이 멈춘다. 이 기기에
    // 없는 대화는 기다리지 않고, 내려받기가 끝나는 대로 다시 읽어 채운다.
    func load(_ course: LoadedCourse?) async {
        Task { await workspace.loadModels() }
        notes = course.map(Self.notes) ?? []
        if course == nil { await loadElsewhere() }
        guard let folder = folder(course) else {
            chatsRead = true
            return
        }
        while !Task.isCancelled {
            let before = edits
            let read = await Task.detached(priority: .userInitiated) { folder.available() }.value
            guard !Task.isCancelled else { return }
            // 읽는 동안 이 패널이 대화를 고쳐 썼으면 읽은 것이 옛것일 수 있다.
            guard before == edits else { continue }
            merge(read.chats)
            chatsRead = true
            away = read.away
            guard read.away > 0 else { return }
            var left = read.away
            while left >= read.away {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                left = await Task.detached { folder.away() }.value
            }
        }
    }

    // 답을 기다리는 질문은 메모리에만 있다. 그 대화를 디스크에서 읽은 것으로 바꾸면 질문이 대화에서 빠진다.
    private func merge(_ read: [StoredDocument<Chat>]) {
        let kept = sending ? chats.filter { $0.model.id == answering } : []
        chats = kept + read.filter { doc in !kept.contains { $0.model.id == doc.model.id } }
        if !chats.contains(where: { $0.model.id == chatID }) { chatID = nil }
    }

    // 아직 iCloud에서 내려받는 중인 대화의 수다.
    private(set) var away = 0
    // 대화 목록을 한 번이라도 읽었는지다. 읽기 전에는 최근 대화와 기다리는 제안이 없는 것이 아니라 아직 모르는 것이다.
    private(set) var chatsRead = false
    @ObservationIgnored private var edits = 0

    struct WaitingChat: Identifiable, Equatable {
        var id: UUID
        var title: String
        var count: Int
    }

    // 승인을 기다리는 제안이 있는 대화다. 대화를 떠나면 그 제안이 보이지 않으므로 패널이 따로 모아 보인다.
    var waitingChats: [WaitingChat] {
        let applied = Set(workspace.courses.flatMap { $0.file.appliedProposals ?? [] })
        return chats.compactMap { doc in
            let count = doc.model.markingApplied(applied).waiting(targets: Actions.targets).count
            return count == 0 ? nil : WaitingChat(id: doc.model.id, title: doc.model.title, count: count)
        }
    }

    // 과목 밖 패널(오늘, 성적)은 과목의 대화를 열 수 없다. 그래도 제안이 어느 과목에서 기다리는지는 여기서 보여야
    // 그 과목으로 간다. 과목 패널은 채우지 않는다.
    struct WaitingCourse: Identifiable, Equatable {
        var id: UUID
        var title: String
        var count: Int
        var accent: CourseAccent
    }

    private var elsewhere: [UUID: [Chat]] = [:]

    private func loadElsewhere() async {
        let folders = workspace.courses.map { ($0.id, $0.store.chatFolder) }
        let read = await Task.detached(priority: .userInitiated) {
            folders.map { ($0.0, $0.1.available().chats.map(\.model)) }
        }.value
        guard !Task.isCancelled else { return }
        elsewhere = Dictionary(read, uniquingKeysWith: { a, _ in a })
    }

    var waitingCourses: [WaitingCourse] {
        let applied = Set(workspace.courses.flatMap { $0.file.appliedProposals ?? [] })
        return workspace.courses.compactMap { course in
            let count = (elsewhere[course.id] ?? []).map { $0.markingApplied(applied).waiting(targets: Actions.targets).count }.reduce(0, +)
            return count == 0 ? nil : WaitingCourse(id: course.id, title: course.title, count: count, accent: workspace.accent(course.id))
        }
    }

    var waitingCount: Int { waitingChats.map(\.count).reduce(0, +) + waitingCourses.map(\.count).reduce(0, +) }

    func dismissWaiting(in chat: UUID, course: LoadedCourse?) {
        guard answering != chat, applying.isEmpty, var doc = document(chat) else { return }
        let dismissed = doc.model.dismissingWaiting(targets: Actions.targets)
        guard dismissed != doc.model else { return }
        doc.model = dismissed
        save(doc, course: course)
    }

    var recentChats: [SelectOption<UUID>] {
        chats.prefix(3).map { SelectOption(id: $0.model.id, label: $0.model.title) }
    }

    func loadOpenNote(_ id: UUID?, alsoOpen: [UUID] = [], course: LoadedCourse?) {
        openNote = id
        openNoteItem = id.flatMap { noteContext($0, course: course, open: true) }
        alsoOpenItems = alsoOpen.filter { $0 != id }.compactMap { noteContext($0, course: course, open: true) }
    }

    static func notes(_ course: LoadedCourse) -> [NoteFile] {
        course.store.notes(in: course.file).filter { $0.meta.id != nil }
    }

    func noteId(titled title: String, course: LoadedCourse?) -> UUID? {
        course.map { $0.store.notes(in: $0.file) }?.linked(title)?.meta.id
    }

    func noteContext(_ id: UUID, course: LoadedCourse?, open: Bool) -> ContextItem? {
        // 노트 목록은 이미 읽어 둔 과목 문서로 찾는다. `note(id:)`는 그때마다 `course.json`을 디스크에서 다시 읽는다.
        guard let course, let note = course.store.note(id: id, in: course.file), let text = try? course.store.read(note) else { return nil }
        let body = Frontmatter.split(text).body
        let images = course.store.contextImages(of: note, body: body).map { ContextItem.Image(name: $0.name, data: $0.data) }
        return ContextBuilder.note(
            id: id, title: note.title, path: course.store.notePath(of: note.url), body: body, images: images, open: open)
    }

    func materialContext(_ material: Material, course: LoadedCourse?) -> ContextItem? {
        guard let course else { return nil }
        do {
            guard let text = try course.store.contextText(ofMaterial: material.path), !text.isEmpty else {
                workspace.error = String(localized: .claudeMaterialUnreadable)
                return nil
            }
            return ContextBuilder.material(path: material.path, text: text)
        } catch {
            workspace.report(error)
            return nil
        }
    }

    // MARK: Context

    func addContext(_ id: UUID, course: LoadedCourse?) {
        if let m = materials(course).first(where: { $0.id == id }) {
            add(materialContext(m, course: course))
        } else {
            add(noteContext(id, course: course, open: false))
        }
    }

    func add(_ item: ContextItem?) {
        guard let item else { return }
        removed.remove(item.id)
        added.removeAll { $0.id == item.id }
        added.append(item)
    }

    func remove(_ item: ContextItem) { removed.insert(item.id) }

    // 화면이 맥락과 함께 넘긴 요청이다(`\.askClaude`). 글이 있으면 새 대화로 바로 보낸다. 하던 대화에 이어 보내면 그 대화의 주제와
    // 섞인다. 키가 없거나 다른 답을 받는 중이면 보낼 수 없으므로 새 대화의 입력 칸에 둔다.
    func take(_ ask: ContextAsk, course: LoadedCourse?) {
        guard let question = ask.question else { return ask.items.forEach { add($0) } }
        select(nil)
        // 새 대화는 이 요청의 항목만 싣는다. 더해 둔 항목은 대화를 바꿔도 남으므로, 앞의 요청이 실은 다른 카드와 그 쪽 그림이
        // 함께 가면 어느 카드를 묻는지 흐려진다.
        added = []
        ask.items.forEach { add($0) }
        if hasKey, !needsModel, !sending { send(question, course: course) } else { draft = question }
    }

    // 끌어다 놓은 파일을 맥락에 더한다. 이 과목의 노트나 자료면 그 항목으로 싣고, 바깥 파일이면 글이나 그림으로 싣는다.
    @discardableResult
    func attach(_ url: URL, course: LoadedCourse?) -> Bool {
        let path = url.standardizedFileURL.path
        if let note = notes.first(where: { $0.url.standardizedFileURL.path == path }), let id = note.meta.id {
            add(noteContext(id, course: course, open: false))
            return true
        }
        if let course, let material = materials(course).first(where: { course.store.fileURL($0.path).standardizedFileURL.path == path }) {
            add(materialContext(material, course: course))
            return true
        }
        guard let read = try? CourseStore.attachment(at: url), read.text?.isEmpty == false || read.image != nil else {
            workspace.error = String(localized: .claudeMaterialUnreadable)
            return false
        }
        let name = read.image == nil ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent + ".jpg"
        add(ContextBuilder.attachment(name: name, text: read.text, image: read.image))
        return true
    }

    // 마이크 단추다. 듣는 중이면 끝내고, 아니면 시작한다. 강의를 녹음하는 중에는 시작하지 않는다. 녹음이 마이크를 쓰고 있고,
    // 질문하는 목소리가 강의 받아쓰기에 섞이면 안 된다.
    func toggleVoice(course: LoadedCourse?) async {
        if voice.state != .idle {
            let refining = String(localized: .claudeVoiceRefining)
            if voice.state == .listening, WhisperModel.shared.ready { status = refining }
            await voice.stop()
            heard()
            spokenAfter = nil
            if status == refining { status = nil }
            return
        }
        guard !workspace.recorder.isActive else {
            status = String(localized: .claudeVoiceRecording)
            return
        }
        spokenAfter = draft
        spokenDraft = draft
        await voice.start(locale: workspace.captionLocale(of: course), hints: course?.file.dictationHints)
        if let failure = voice.failure {
            status = failure
            spokenAfter = nil
        }
    }

    // MARK: Model

    var modelOptions: [ModelOption] { workspace.modelOptions(workspace.settings.modelChoices) }
    // 대화 작업의 모델이다. 설정에서 고르지 않았으면 비어 있다.
    var defaultModel: String { workspace.settings.modelID(for: .chat) ?? "" }
    // 모델 없이는 보낼 수 없다.
    var needsModel: Bool { client == nil && hasKey && chatModel.isEmpty }
    var chatModel: String { (chatID == nil ? newChatModel : chat?.model) ?? defaultModel }
    var chatModelName: String { modelOptions.first { $0.id == chatModel }?.name ?? ModelName.display(chatModel) }
    var defaultModelName: String { modelOptions.first { $0.id == defaultModel }?.name ?? ModelName.display(defaultModel) }
    var overridesModel: Bool { chatModel != defaultModel }

    // 대화의 모델만 바꾸고 설정의 기본값은 그대로 둔다. 기본값과 같은 모델을 고르면 덮어쓰기를 지운다.
    func chooseModel(_ id: String, course: LoadedCourse?) {
        let chosen = id == defaultModel ? nil : id
        guard !sending else { return }
        guard var doc = chats.first(where: { $0.model.id == chatID }) else {
            newChatModel = chosen
            return
        }
        guard doc.model.model != chosen else { return }
        doc.model.model = chosen
        save(doc, course: course)
    }

    // 받아쓴 글을 입력 칸에 채운다. 전송은 사용자가 한다.
    func heard() {
        guard let before = spokenAfter else { return }
        // 멈춘 뒤 다시 받아쓰는 몇 초 사이에 사용자가 고치거나 보낸 글은 덮지 않는다.
        if voice.state != .listening, draft != spokenDraft { return }
        let spoken = voice.text
        draft = spoken.isEmpty ? before : before + (before.isEmpty || before.last?.isWhitespace == true ? "" : " ") + spoken
        spokenDraft = draft
    }

    func attach(_ urls: [URL], course: LoadedCourse?) -> Bool {
        var added = false
        for url in urls where attach(url, course: course) { added = true }
        return added
    }

    // 클립보드에 그림만 있으면 맥락에 더한다. 글이 있으면 false를 돌려주어 붙여넣기가 평소대로 글을 넣게 한다.
    func pasteImage() -> Bool {
        #if os(macOS)
        let board = NSPasteboard.general
        guard board.string(forType: .string) == nil, let data = board.data(forType: .png) ?? board.data(forType: .tiff) else {
            return false
        }
        #else
        guard !UIPasteboard.general.hasStrings, let data = UIPasteboard.general.image?.pngData() else { return false }
        #endif
        return attach(image: data)
    }

    @discardableResult
    func attach(image data: Data) -> Bool {
        guard let image = CourseStore.attachmentImage(data) else { return false }
        pasted += 1
        add(ContextBuilder.attachment(name: String(localized: .claudePastedImage(pasted)) + ".jpg", text: nil, image: image))
        return true
    }

    #if os(iOS)
    // iPad와 iPhone은 글 칸의 붙여넣기를 가로챌 수 없어, 맥락 줄의 붙여넣기 단추가 클립보드의 그림을 넘겨준다.
    func paste(_ providers: [NSItemProvider]) {
        for provider in providers {
            _ = provider.loadDataRepresentation(for: .image) { data, _ in
                guard let data else { return }
                Task { @MainActor in self.attach(image: data) }
            }
        }
    }
    #endif

    // 뺀 선택도 새로 고르면 다시 싣는다. 빼기는 그때 고른 글에 한 것이다.
    func pick(_ item: ContextItem?) {
        guard item != selection else { return }
        selection = item
        removed.remove(ContextBuilder.selectionID)
    }

    // MARK: Sending

    func send(_ question: String, course: LoadedCourse?) {
        guard hasKey, !sending else { return }
        // 접은 채로 보내면 답이 보이지 않으므로 펼친다.
        compact = false
        // "다시 보내기"는 입력 칸의 글이 아니라 실패한 질문을 보낸다. 그사이 새로 쓴 글은 지우지 않는다.
        if draft.trimmingCharacters(in: .whitespacesAndNewlines) == question { draft = "" }
        let open = chats.first { $0.model.id == chatID }
        let edited = editing
        editing = nil
        if let edited, let open, let i = open.model.messages.firstIndex(where: { $0.id == edited }) {
            var base = open
            base.model.messages.removeSubrange(i...)
            ask(question, in: base, instead: open, edited: edited, course: course)
        } else {
            ask(question, in: open, course: course)
        }
    }

    // 마지막 질문과 답만 고치거나 다시 받는다. 그 답의 제안을 이미 적용했으면 둘 다 막는다. 답을 바꾸면 적용한 기록이 대화에서
    // 사라지기 때문이다.
    static func lastExchange(_ chat: Chat) -> (question: ChatMessage, answer: ChatMessage)? {
        let messages = chat.messages
        guard messages.count >= 2, let answer = messages.last, answer.role == .assistant,
            case let question = messages[messages.count - 2], question.role == .user,
            answer.proposals?.contains(where: { $0.applied == true }) != true
        else { return nil }
        return (question, answer)
    }

    func retry(course: LoadedCourse?) {
        guard hasKey, !sending, applying.isEmpty, let chat, let last = Self.lastExchange(chat),
            let open = chats.first(where: { $0.model.id == chatID })
        else { return }
        var base = open
        base.model.messages.removeLast(2)
        editing = nil
        ask(last.question.text, in: base, instead: open, course: course)
    }

    func edit(_ question: UUID) {
        guard !sending, applying.isEmpty, let chat, let last = Self.lastExchange(chat), last.question.id == question else { return }
        editing = question
        draft = last.question.text
    }

    func cancelEditing() {
        guard editing != nil else { return }
        editing = nil
        draft = ""
    }

    // `original`은 고치거나 다시 받기 전의 대화다. 요청이 실패하면 그 대화로 되돌린다.
    private func ask(
        _ question: String, in base: StoredDocument<Chat>?, instead original: StoredDocument<Chat>? = nil, edited: UUID? = nil,
        course: LoadedCourse?
    ) {
        // 노트는 열 때 읽었고 그 뒤에 고쳤을 가능성이 크므로 디스크에서 다시 읽는다.
        loadOpenNote(openNote, course: course)
        let context = built(course)
        var doc = base ?? StoredDocument(new: Chat(device: workspace.device, at: .now, title: String(question.prefix(40))))
        if base == nil {
            doc.model.model = newChatModel
            newChatModel = nil
        }
        // 고르지 않고 대화를 이어 가면 그 제안은 거절한 것으로 본다. 그러지 않으면 묵은 제안이 대화 위쪽에 쌓여 잊힌다.
        // 거절은 되돌릴 수 있고, 되돌린 제안은 대화 끝에 다시 보인다.
        doc.model = doc.model.dismissingWaiting(targets: Actions.targets)
        doc.model.messages.append(ChatMessage(role: .user, text: question, at: .now, context: context.included.map(\.title)))

        // 실패한 요청이 쓰다 만 대화를 남기지 않도록, 질문은 답이 올 때까지 메모리에만 둔다.
        replace(doc)
        chatID = doc.model.id
        answering = doc.model.id
        sending = true
        status = nil
        failed = nil
        errored = false
        stopped = false
        partial = nil
        tool = nil

        let tools = client == nil ? workspace.panelTools() : nil
        let metered = self.client != nil || tools != nil
        let step = step
        spent = metered ? 0 : nil
        cap = step
        let budget = metered ? AnswerBudget(cap: step) { [weak self] spent in await self?.extend(at: spent) ?? false } : nil
        let client = (client?(course) ?? workspace.claude(for: course)).choosing(doc.model.model, for: .chat)
        let asked = doc.model
        let stream = AnswerStream()
        answer = Task {
            var doc = doc
            // 조각마다 갱신하면 그때마다 대화를 다시 그리므로, 0.5초마다 보인다.
            let ticker = Task { @MainActor in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    let now = stream.now
                    if partial != now.text { partial = now.text }
                    if tool != now.tool { tool = now.tool }
                    if toolInput != now.toolInput { toolInput = now.toolInput }
                    if let used = now.spent, spent != used { spent = used }
                }
            }
            defer { ticker.cancel(); partial = nil; tool = nil; toolInput = ""; spent = nil }

            do {
                let reply = try await client.reply(to: asked, context: context, targets: Actions.targets, tools: tools, budget: budget) {
                    stream.take($0)
                }
                if reply.capped == true { status = String(localized: .claudeCapStopped(Usage.text(cap))) }
                let reads = Self.reads(stream.used)
                doc.model.messages.append(
                    ChatMessage(
                        role: .assistant, text: reply.text, at: .now, proposals: reply.proposals, reads: reads.isEmpty ? nil : reads))
                doc.model.touch(by: workspace.device, at: .now)
                let saved = doc
                // folio:not-an-action chat history is not an action
                workspace.perform { try self.folder(course)?.save(saved) }
            } catch {
                // API 프로바이더는 취소된 요청을 `CancellationError`가 아니라 URL 오류로 알린다.
                stopped = Task.isCancelled
                status = stopped ? String(localized: .claudeStatusStopped) : ClaudeFailure.message(for: error)
                if let original {
                    doc = original
                    errored = true
                    // 고쳐 쓴 질문은 버리지 않고 다시 고치는 중으로 돌려놓는다.
                    if let edited, drafts[doc.model.id, default: ""].isEmpty {
                        drafts[doc.model.id] = question
                        editing = edited
                    }
                } else {
                    doc.model.messages.removeLast()
                    failed = question
                }
            }

            if doc.model.messages.isEmpty {
                chats.removeAll { $0.model.id == doc.model.id }
                if chatID == doc.model.id { chatID = nil }
            } else {
                replace(doc)
            }
            // 실패한 질문은 그 대화의 입력 칸으로 되돌려 고쳐 보낼 수 있게 한다. 그사이 쓴 글이 있으면 덮지 않는다.
            if failed == question {
                let key: UUID? = doc.model.messages.isEmpty ? nil : doc.model.id
                if drafts[key, default: ""].isEmpty { drafts[key] = question }
            }
            answering = nil
            sending = false
            answer = nil
        }
    }

    func stop() {
        answerCap(false)
        answer?.cancel()
    }

    // 도구 반복이 상한에 닿으면 다음 요청을 보내기 전에 여기서 기다린다. 묻는 동안 답은 멈춰 있고 토큰도 더 쓰지 않는다.
    private func extend(at spent: Int) async -> Bool {
        self.spent = spent
        overCap = spent
        let more = await withCheckedContinuation { capAnswer = $0 }
        overCap = nil
        if more { cap += step }
        return more
    }

    func answerCap(_ more: Bool) {
        capAnswer?.resume(returning: more)
        capAnswer = nil
    }

    var step: Int { workspace.settings.answerCapTokens }

    // 화면 확인의 요청을 따른다. 앞 요청이 남긴 상태를 지우고 새 요청의 상태만 둔다.
    func follow(_ requests: Set<ScreenRequest>) {
        let shows = requests.compactMap { request -> ScreenRequest.ClaudeShow? in
            if case .claudeShow(let show) = request { show } else { nil }
        }
        guard !shows.isEmpty || followed else { return }
        followed = !shows.isEmpty
        draft = ""
        cancelEditing()
        shownContext = []
        openChanges = false
        renaming = nil
        compact = false
        applying = []
        newChatModel = nil
        if capAnswer == nil {
            overCap = nil
            if !sending { spent = nil }
        }
        pick(nil)
        for show in shows {
            switch show {
            case .applying:
                guard let answer = chat?.messages.last(where: { $0.role == .assistant }),
                    let waiting = answer.proposals?.firstIndex(where: { $0.applied != true && $0.dismissed != true })
                else { break }
                applying = [ProposalRef(message: answer.id, index: waiting)]
            case .draft(let text): draft = text
            case .editing: if let chat, let last = Self.lastExchange(chat) { edit(last.question.id) }
            case .context: shownContext = Set(chat?.messages.last { $0.role == .assistant }.map { [$0.id] } ?? [])
            case .changes: openChanges = true
            case .renaming: startRenaming()
            case .compact: compact = true
            case .otherModel: newChatModel = workspace.settings.modelChoices.first { $0 != defaultModel }
            case .overCap:
                cap = step
                spent = step
                overCap = step
            case .selection(let text): pick(ContextBuilder.selection(text, in: chat?.title ?? ""))
            }
        }
    }

    private var followed = false

    func startRenaming() { renaming = chat?.title }

    func rename(course: LoadedCourse?) {
        let title = renaming?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        renaming = nil
        guard !sending, !title.isEmpty, var doc = chats.first(where: { $0.model.id == chatID }), doc.model.title != title else { return }
        doc.model.title = title
        save(doc, course: course)
    }

    func removeChat(course: LoadedCourse?) {
        guard !sending, let doc = chats.first(where: { $0.model.id == chatID }) else { return }
        // folio:not-an-action chat history is not an action
        workspace.perform { try self.folder(course)?.remove(doc) }
        chats.removeAll { $0.model.id == doc.model.id }
        edits += 1
        drafts[doc.model.id] = nil
        select(nil)
    }

    func replace(_ doc: StoredDocument<Chat>) {
        edits += 1
        chats.removeAll { $0.model.id == doc.model.id }
        chats.insert(doc, at: 0)
    }

    func handle(_ url: URL, course: LoadedCourse?) {
        let parts = url.pathComponents
        guard parts.count >= 3, let id = UUID(uuidString: parts[2]),
            let message = chat?.messages.first(where: { $0.id == id })
        else { return }

        switch parts[1] {
        case "apply":
            guard parts.count == 4, let index = Int(parts[3]) else { break }
            apply(message: id, index: index, course: course, confirmed: false)
        case "applyall":
            applyAll(message: id, course: course, confirmed: false)
        case "copy":
            #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(message.text, forType: .string)
            #else
            UIPasteboard.general.string = message.text
            #endif
            status = String(localized: .claudeStatusCopied)
        case "dismiss":
            guard parts.count == 4, let index = Int(parts[3]) else { break }
            dismiss(message: id, only: index, to: true, course: course)
        case "restore":
            guard parts.count == 4, let index = Int(parts[3]) else { break }
            dismiss(message: id, only: index, to: false, course: course)
        case "dismissall":
            dismiss(message: id, only: nil, to: true, course: course)
        case "stop":
            if let chat { workspace.jobs.cancel(.proposals(chat: chat.id)) }
        case "retry":
            retry(course: course)
        case "edit":
            edit(id)
        case "context":
            shownContext.formSymmetricDifference([id])
        default:
            break
        }
        failed = nil
    }

    // MARK: Proposals

    func page(_ chat: Chat) -> String {
        // 차례를 기다리는 제안은 단추 대신 진행 중임만 보이므로 막힌 이유를 구하지 않는다. 구하면 제안 하나를 적용해 폴더가
        // 바뀔 때마다 남은 제안을 모두 dry run으로 다시 돌려, 제안 n개를 적용하는 데 dry run이 n²번 돈다.
        let queued = Set(
            applying.compactMap { ref in
                chat.messages.first { $0.id == ref.message }?.proposals.flatMap { $0.indices.contains(ref.index) ? $0[ref.index] : nil }
            })
        // 적용하는 중에는 그 답을 고치거나 다시 받지 못하게 한다. 답을 바꾸면 적용하고 있는 제안이 대화에서 사라진다.
        return Self.html(
            chat, partial: sending && answering == chatID ? partial : nil, busy: sending || !applying.isEmpty,
            shownContext: shownContext, openChanges: openChanges, superseded: superseded(chat), applying: applying,
            job: workspace.job(.proposals(chat: chat.id)), callouts: CalloutTable(workspace.settings), render: rendered,
            describe: { queued.contains($0) ? self.queuedLine($0) : self.describe($0) })
    }

    // 말풍선의 글은 바뀌지 않는데 답을 쓰는 동안 페이지를 1초에 두 번, 제안을 적용할 때마다 한 번 다시 만든다. 그래서 그린
    // HTML을 글마다 기억한다.
    func rendered(_ text: String, _ callouts: CalloutTable) -> String {
        if renderedCallouts != callouts {
            renderedAnswers = [:]
            renderedCallouts = callouts
        }
        if let html = renderedAnswers[text] { return html }
        let html = HTMLRenderer.render(answer: text, callouts: callouts)
        renderedAnswers[text] = html
        return html
    }

    @ObservationIgnored private var renderedAnswers: [String: String] = [:]
    @ObservationIgnored private var renderedCallouts: CalloutTable?

    private func queuedLine(_ proposal: ActionProposal) -> ProposalLine {
        if let text = lastText[proposal] { return ProposalLine(text: text) }
        return ProposalLine(text: workspace.action(proposal).map { ProposalPhrase.pending(workspace.summary($0)) } ?? proposal.command)
    }

    func superseded(_ chat: Chat) -> Set<ProposalRef> { chat.supersededProposals(targets: Actions.targets) }

    // 줄마다 dry run을 돌리고, 답을 쓰는 동안 페이지를 1초에 두 번 다시 그린다. 그래서 폴더가 바뀔 때까지 계산한 줄을
    // 다시 쓴다.
    func describe(_ proposal: ActionProposal) -> ProposalLine {
        if linesRevision != workspace.dataRevision {
            lines = [:]
            linesRevision = workspace.dataRevision
        }
        if let line = lines[proposal] { return line }

        described += 1
        let line: ProposalLine
        if let action = workspace.action(proposal) {
            let pending = proposal.applied != true
            // 기다리는 제안은 할 일의 꼴로 보인다. 완료 문구 그대로면 이미 한 일처럼 읽힌다.
            let summary = pending ? workspace.summary(action) : proposal.done ?? workspace.summary(action)
            line = ProposalLine(
                text: pending ? ProposalPhrase.pending(summary) : summary, refusal: pending ? workspace.refusal(action) : nil,
                change: pending ? change(proposal) : nil)
        } else {
            line = ProposalLine(text: proposal.command, refusal: String(localized: .claudeProposalUnknown))
        }
        lines[proposal] = line
        lastText[proposal] = line.text
        return line
    }

    @ObservationIgnored private var lines: [ActionProposal: ProposalLine] = [:]
    @ObservationIgnored private var lastText: [ActionProposal: String] = [:]
    @ObservationIgnored private var linesRevision = -1
    @ObservationIgnored private(set) var described = 0

    // 액션의 필드는 FolioActions 안에서만 보이므로 제안의 입력에서 읽는다.
    func change(_ proposal: ActionProposal) -> ProposalLine.Change? {
        func string(_ key: String) -> String? { if case .string(let s)? = proposal.input[key] { s } else { nil } }
        switch proposal.command {
        case NoteWrite.command:
            guard let text = string("text"), let course = string("course").flatMap(UUID.init(uuidString:)).flatMap(workspace.course),
                let path = string("note"), let note = course.store.note(at: path, in: course.file),
                let old = try? course.store.read(note)
            else { return nil }
            return .rewrite(TextDiff.lines(from: old, to: text))
        case NoteEdit.command:
            let replacements =
                proposal.input["replacements"].flatMap {
                    try? JSONDecoder().decode([NoteEdit.Replacement].self, from: JSONEncoder().encode($0))
                } ?? []
            return .edit(replacements, append: string("append").flatMap { $0.isEmpty ? nil : $0 })
        case NoteFigureAdd.command, NoteFigureWrite.command:
            // 쓸 때와 같이 스타일과 수식 모양을 넣어 보여 준다. 넣지 않으면 다크에서 글자가 사라지고 `$…$`가 그대로 보인다.
            return string("svg").map { .figure((try? NoteFigureFinish.finish($0).svg) ?? $0) }
        default:
            return nil
        }
    }

    static func offered(
        _ message: ChatMessage, superseded: Set<ProposalRef>, applying: Set<ProposalRef> = [], describe: (ActionProposal) -> ProposalLine
    ) -> [Int] {
        var offered: [Int] = []
        for (i, p) in (message.proposals ?? []).enumerated() where p.applied != true && p.dismissed != true {
            let ref = ProposalRef(message: message.id, index: i)
            guard !superseded.contains(ref), !applying.contains(ref) else { continue }
            switch waiting(message, i, superseded: superseded, describe: describe) {
            case nil: if describe(p).refusal == nil { offered.append(i) }
            case .earlier(let before)?: if before.allSatisfy(offered.contains) { offered.append(i) }
            case .blocked?: break
            }
        }
        return offered
    }

    static func waiting(
        _ message: ChatMessage, _ index: Int, superseded: Set<ProposalRef>,
        describe: (ActionProposal) -> ProposalLine
    ) -> ChatMessage.Waiting? {
        let proposals = message.proposals ?? []
        return message.waiting(index) { j in
            superseded.contains(ProposalRef(message: message.id, index: j)) || proposals[j].dismissed == true
                || describe(proposals[j]).refusal != nil
        }
    }

    static func reason(_ waiting: ChatMessage.Waiting) -> String {
        switch waiting {
        case .earlier(let before): String(localized: .claudeProposalWaiting(before.map { String($0 + 1) }.joined(separator: ", ")))
        case .blocked(let before): String(localized: .claudeProposalWaitingBlocked(before.map { String($0 + 1) }.joined(separator: ", ")))
        }
    }

    func confirm(_ pending: PendingProposal, course: LoadedCourse?) {
        if let index = pending.index {
            apply(message: pending.message, index: index, course: course, confirmed: true)
        } else {
            applyAll(message: pending.message, course: course, confirmed: true)
        }
    }

    func apply(message: UUID, index: Int, course: LoadedCourse?, confirmed: Bool) {
        let ref = ProposalRef(message: message, index: index)
        guard let doc = current,
            let m = doc.model.messages.firstIndex(where: { $0.id == message }),
            let proposals = doc.model.messages[m].proposals, proposals.indices.contains(index),
            case let proposal = proposals[index], proposal.applied != true, !isApplying(in: doc.model),
            let action = workspace.action(proposal)
        else { return }

        if let waiting = Self.waiting(doc.model.messages[m], index, superseded: superseded(doc.model), describe: describe) {
            workspace.error = Self.reason(waiting)
            return
        }
        if !confirmed, let question = workspace.confirmation(action) {
            confirming = PendingProposal(message: message, index: index, question: question)
            return
        }

        let done = workspace.summary(action)
        let picked = Picked(ref: ref, proposal: proposal, action: action)
        applying.insert(ref)
        start(in: doc.model.id, [ref]) { [self] in
            if await run([picked], in: doc.model.id, course: course) == 1 { status = String(localized: .claudeStatusApplied(done)) }
        }
    }

    // 거절은 파일을 바꾸지 않고 대화에만 남기므로 묻지 않는다. 되돌리면 다시 승인을 기다린다. `only`가 없으면 그 답에서
    // 기다리는 제안을 모두 거절한다.
    func dismiss(message: UUID, only index: Int?, to dismissed: Bool, course: LoadedCourse?) {
        guard var doc = current, !isApplying(in: doc.model), let m = doc.model.messages.firstIndex(where: { $0.id == message }),
            let proposals = doc.model.messages[m].proposals
        else { return }
        let replaced = superseded(doc.model)
        for i in proposals.indices where index == nil || i == index {
            let ref = ProposalRef(message: message, index: i)
            // 대체된 제안은 거절할 것이 없어 건너뛴다. 되돌릴 때는 보지 않는다. 거절한 뒤에 대체된 제안은 "되돌리기"를 보이므로,
            // 여기서 건너뛰면 단추를 눌러도 아무 일이 없다.
            guard proposals[i].applied != true, !applying.contains(ref), !dismissed || !replaced.contains(ref) else { continue }
            doc.model.messages[m].proposals?[i].dismissed = dismissed ? true : nil
        }
        guard doc.model.messages[m].proposals != proposals else { return }
        save(doc, course: course)
    }

    func applyAll(message: UUID, course: LoadedCourse?, confirmed: Bool) {
        guard let doc = current, !isApplying(in: doc.model),
            let m = doc.model.messages.firstIndex(where: { $0.id == message })
        else { return }
        let proposals = doc.model.messages[m].proposals ?? []
        let offered = Self.offered(doc.model.messages[m], superseded: superseded(doc.model), applying: applying, describe: describe)
        let picked = offered.compactMap { i in
            workspace.action(proposals[i]).map { Picked(ref: ProposalRef(message: message, index: i), proposal: proposals[i], action: $0) }
        }
        guard !picked.isEmpty else { return }
        // 검사하는 동안에도 고른 제안은 진행 중으로 보인다. 그사이 같은 제안을 다시 누르지 못한다.
        applying.formUnion(picked.map(\.ref))
        start(in: doc.model.id, picked.map(\.ref)) { [self] in
            // 일반 dry run은 course.json을 다음 제안으로 넘기지만 파일은 쓰지 않는다. 그래서 답이 먼저 만드는 노트 위에
            // 쌓인 제안은 그 노트가 있는 staged copy에서 다시 검사한다.
            let (actions, seeds) = (picked.map(\.action), picked.map(\.proposal.id))
            var refusal = await workspace.refusalOutside(actions, seeds: seeds)
            if refusal != nil, picked.contains(where: { $0.proposal.after?.isEmpty == false }) {
                refusal = await workspace.stagedRefusalOutside(actions, seeds: seeds)
            }
            if let refused = refusal {
                applying.subtract(picked.map(\.ref))
                workspace.error = String(localized: .claudeProposalBlocked(picked[refused.index].ref.index + 1, refused.reason))
                return
            }
            let questions = picked.compactMap { workspace.confirmation($0.action) }
            if !confirmed, !questions.isEmpty {
                applying.subtract(picked.map(\.ref))
                confirming = PendingProposal(message: message, index: nil, question: Self.question(questions))
                return
            }
            let applied = await run(picked, in: doc.model.id, course: course)
            if applied == picked.count { status = String(localized: .claudeStatusAppliedAll(applied)) }
        }
    }

    // 확인 창은 시스템 대화상자라 글이 길어도 스크롤하지 않고 창 밖으로 넘친다. 넘치면 단추가 창 밖에 그려져 눌리지 않는다.
    // 그래서 몇 줄만 보이고 나머지는 개수로 센다. 제안마다의 문구는 패널에 남아 있다.
    static func question(_ questions: [String], shown: Int = 3) -> String {
        guard questions.count > shown + 1 else { return questions.joined(separator: "\n") }
        return (questions.prefix(shown) + [String(localized: .claudeProposalConfirmMore(questions.count - shown))]).joined(separator: "\n")
    }

    // 제안 적용은 대화의 일(`Jobs`)로 돌려 멈추기 단추로 멈출 수 있게 한다. 대화마다 한 번에 하나만 돈다.
    private func start(in chat: UUID, _ refs: [ProposalRef], _ work: @escaping @MainActor () async -> Void) {
        let key = Jobs.Key.proposals(chat: chat)
        guard workspace.jobs.start(key, work) else {
            applying.subtract(refs)
            return
        }
        applyTask = workspace.jobs.task(key)
    }

    // 잠금은 그 대화에만 건다. 다른 대화의 제안을 적용하는 동안에도 이 대화의 제안은 적용하고 거절할 수 있다.
    private func isApplying(in chat: Chat) -> Bool {
        workspace.jobs.isRunning(.proposals(chat: chat.id)) || Self.applying(applying, in: chat)
    }

    static func applying(_ applying: Set<ProposalRef>, in chat: Chat) -> Bool {
        chat.messages.contains { m in applying.contains { $0.message == m.id } }
    }

    private struct Picked: Sendable {
        var ref: ProposalRef
        var proposal: ActionProposal
        var action: any Action
    }

    // 고른 제안을 답의 차례대로 main actor 밖에서 실행하고 실행한 수를 돌려준다(`Workspace.runOutside`). 하나가 실패하면
    // 거기서 멈춘다. 그동안 앱은 다른 일을 받고, 패널은 적용한 제안을 하나씩 보인다. 문제집을 만드는 제안은 그 PDF를 화면
    // 밖에서 그리고 빌드한 뒤에 실행한다(`Workspace.prebuilt`). 빌드는 앞의 제안을 실행한 뒤에 시작한다. 앞의 제안이 쓴 문제와
    // 그림이 문제집에 들어가야 하기 때문이다. LaTeX 자료와 노트를 빌드하는 제안도 같은 까닭으로 컴파일을 먼저 한다
    // (`Workspace.compiled`). 둘 다 쓰기 잠금 밖에서 해서, 그사이 화면의 쓰기가 기다리지 않는다.
    private func run(_ picked: [Picked], in chat: UUID, course: LoadedCourse?) async -> Int {
        applying.formUnion(picked.map(\.ref))
        var rest = picked[...], applied = 0, told: [String] = [], failure: String?, stopped = false
        queue: while var next = rest.first {
            do {
                if let building = next.action as? any TexBuilding, !building.isBuilt {
                    if let refused = await workspace.refusalOutside([building], seeds: [next.proposal.id]) {
                        failure = refused.reason
                        break queue
                    }
                    next.action = try await workspace.compiled(building)
                } else if let making = next.action as? any CollectionMaking, !making.isBuilt {
                    // 어차피 거절될 제안은 빌드하지 않는다.
                    if let refused = await workspace.refusalOutside([making], seeds: [next.proposal.id]) {
                        failure = refused.reason
                        break queue
                    }
                    let built = try await workspace.prebuilt(making)
                    next.action = built.action
                    told += [built.undrawn].compactMap { $0 }
                }
                // 멈추면 빌드한 PDF를 Study에 두는 액션을 돌리지 않는다. 빌드는 임시 빌드 폴더에만 쓰므로 쓰다 만 파일이 남지 않는다.
                try Task.checkCancellation()
                let done = workspace.summary(next.action)
                do { try await workspace.runOutside(next.action, proposal: next.proposal) } catch let e as ActionError where e == .applied {
                }
                mark(next.ref, in: chat, course: course, saving: false) {
                    $0.applied = true
                    $0.failure = nil
                    $0.done = done
                }
            } catch is CancellationError {
                stopped = true
                break queue
            } catch {
                failure = workspace.explain(error)
                break queue
            }
            applying.remove(next.ref)
            applied += 1
            rest = rest.dropFirst()
        }
        // 실패했으면 멈춘 제안에 이유를 남긴다. `told`는 적용하면서 사용자에게 알릴 것이다(그리지 못한 그림). 실패한 이유와 함께
        // 한 번에 보인다. 따로 보이면 뒤의 것이 앞의 것을 덮는다.
        if let failure, let stopped = rest.first { mark(stopped.ref, in: chat, course: course, saving: false) { $0.failure = failure } }
        // 적용한 제안마다 대화 파일을 다시 쓰지 않고 끝에서 한 번 쓴다. 그사이 앱이 꺼져도 적용한 제안은 과목 문서의
        // `appliedProposals`에 남아 적용한 것으로 보이고 다시 적용되지 않는다.
        if applied > 0 || failure != nil, let doc = document(chat) { save(doc, course: course) }
        applying.subtract(rest.map(\.ref))
        let lines = told + [failure].compactMap { $0 }
        if !lines.isEmpty { workspace.error = lines.joined(separator: "\n") }
        // 사용자가 멈췄으면 제안에 이유를 남기지 않는다. 멈춘 제안은 다시 적용할 수 있다.
        if stopped { status = String(localized: .claudeStatusApplyStopped) }
        return applied
    }

    // 대화의 그 제안을 고쳐 저장한다. 빌드하는 동안 패널이 다른 과목으로 넘어갔으면 그 대화가 메모리에 없어 적지 못한다.
    // 적용한 제안은 과목 문서에도 남으므로(`appliedProposals`) 대화를 다시 열면 적용한 것으로 보인다.
    private func mark(
        _ ref: ProposalRef, in chat: UUID, course: LoadedCourse?, saving: Bool = true, _ change: (inout ActionProposal) -> Void
    ) {
        guard var doc = document(chat), let m = doc.model.messages.firstIndex(where: { $0.id == ref.message }),
            var proposals = doc.model.messages[m].proposals, proposals.indices.contains(ref.index)
        else { return }
        change(&proposals[ref.index])
        doc.model.messages[m].proposals = proposals
        if saving { save(doc, course: course) } else { replace(doc) }
    }

    private func save(_ doc: StoredDocument<Chat>, course: LoadedCourse?) {
        var doc = doc
        doc.model.touch(by: workspace.device, at: .now)
        let saved = doc
        // folio:not-an-action chat history is not an action
        workspace.perform { try self.folder(course)?.save(saved) }
        replace(doc)
    }

    // MARK: Helpers

    enum ToolUse: Equatable {
        case searching, choosing
        case proposing(String)
        case reading(String)
    }

    static func toolUse(_ name: String, input: String = "") -> ToolUse {
        let prefix = "mcp__folio__"
        var tool = name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
        if tool == "action_search" { return .searching }
        if tool == "action_run" {
            // 입력은 이름 뒤에 스트림으로 들어오므로, `action` 값이 다 도착한 뒤에 명령을 보인다.
            guard let match = input.firstMatch(of: /"action"\s*:\s*"([^"\\]+)"/) else { return .choosing }
            tool = String(match.1).replacing(/^folio\s+/, with: "")
        }
        let named = ToolCatalog.name(tool)
        if let write = Actions.all.first(where: { ToolCatalog.name($0.command) == named }) {
            return .proposing(write.command)
        }
        return .reading(tool.replacing("_", with: " "))
    }

    static func toolLabel(_ name: String, input: String = "") -> String {
        switch toolUse(name, input: input) {
        case .searching: String(localized: .claudeToolSearching)
        case .choosing: String(localized: .claudeToolChoosing)
        case .proposing(let command): String(localized: .claudeToolProposing(command))
        case .reading(let tool): String(localized: .claudeToolReading(tool))
        }
    }

    // 답하면서 부른 읽기 도구를 처음 나온 순서로 한 번씩 남긴다. 쓰기는 제안으로 남으므로 뺀다.
    static func reads(_ used: [AnswerStream.Used]) -> [String] {
        var seen: [String] = []
        for use in used {
            if case .reading(let tool) = toolUse(use.name, input: use.input), !seen.contains(tool) { seen.append(tool) }
        }
        return seen
    }

    // `busy`는 답을 기다리는 중이다. 그동안에는 마지막 질문과 답을 고치거나 다시 받을 수 없다. 말풍선마다 `data-id`를 두어
    // 페이지가 바뀐 말풍선만 갈아끼우게 한다(sources/web/src/reader.js).
    static func html(
        _ chat: Chat, partial: String? = nil, busy: Bool = false, shownContext: Set<UUID> = [], openChanges: Bool = false,
        superseded: Set<ProposalRef> = [], applying: Set<ProposalRef> = [], job: JobRun? = nil,
        callouts: CalloutTable = .standard,
        render: (String, CalloutTable) -> String = { HTMLRenderer.render(answer: $0, callouts: $1) },
        describe: (ActionProposal) -> ProposalLine = { ProposalLine(text: $0.command) }
    ) -> String {
        let writing = partial.map {
            #"<div class="msg assistant" data-id="writing">\#(HTMLRenderer.render(answer: $0, callouts: callouts))</div>"#
        }
        let last = busy || partial != nil ? nil : lastExchange(chat)
        func icon(_ action: String, _ id: UUID, _ label: LocalizedStringResource, _ picture: String) -> String {
            let label = escape(String(localized: label))
            return #"<a class="icon" href="folio://action/\#(action)/\#(id)" title="\#(label)" aria-label="\#(label)">\#(picture)</a>"#
        }
        func list(_ title: LocalizedStringResource, _ items: [String]) -> String {
            let rows = items.map { "<li>" + escape($0) + "</li>" }.joined()
            return items.isEmpty ? "" : #"<div class="label">\#(escape(String(localized: title)))</div><ul>\#(rows)</ul>"#
        }
        // 적용하는 동안에는 대화의 다른 단추도 끈다. 앞의 제안이 쓰는 중에 다른 제안이 같은 과목을 바꾸지 않게 하기 위해서다.
        // 자리는 그대로 두어 줄이 흔들리지 않는다.
        let locked = job != nil || Self.applying(applying, in: chat)
        func button(_ kind: String, _ href: String, _ label: String) -> String {
            locked
                ? #"<a class="\#(kind) disabled" aria-disabled="true">\#(label)</a>"#
                : #"<a class="\#(kind)" href="\#(href)">\#(label)</a>"#
        }
        // 진행 중 표시는 `Theme.Motion.spinnerDelay`가 지나야, 멈추기 단추는 설정한 시간이 지나야 보인다. 페이지를 다시 그리면
        // 남은 시간을 다시 재므로 CSS 애니메이션이 처음부터 다시 돌아도 같은 때에 나타난다.
        func wait(_ after: TimeInterval) -> String {
            let left = job.map { after - Date.now.timeIntervalSince($0.started) } ?? 0
            return "--wait: \(Int((Swift.max(0, left) * 1000).rounded()))ms"
        }
        // 멈추기는 대화의 일 전체를 멈춘다. 단추는 지금 적용하는 첫 제안에만 둔다.
        func stop(_ message: UUID) -> String {
            guard let job, !job.stopping else { return "" }
            let wait = wait(Swift.max(job.stopAfter, Theme.Motion.spinnerDelay))
            return #"<a class="stop" href="folio://action/stop/\#(message)" style="\#(wait)">\#(String(localized: .commonStop))</a>"#
        }
        let firstRunning = chat.messages.lazy.compactMap { m in
            (m.proposals ?? []).indices.first { applying.contains(ProposalRef(message: m.id, index: $0)) }
                .map { ProposalRef(message: m.id, index: $0) }
        }.first
        func card(_ m: ChatMessage, _ i: Int, _ p: ActionProposal) -> String {
            var line = describe(p)
            let ref = ProposalRef(message: m.id, index: i)
            // 적용하는 중인 제안은 단추와 막힌 이유 대신 진행 중임만 보인다. 누를 것이 없어야 두 번 적용하지 않는다.
            let running = p.applied != true && applying.contains(ref)
            let replaced = p.applied != true && superseded.contains(ref)
            if p.applied != true, !replaced, let waiting = Self.waiting(m, i, superseded: superseded, describe: describe) {
                line.refusal = Self.reason(waiting)
            }
            let dismissed = p.applied != true && p.dismissed == true
            // 적용할 수 없는 제안도 거절할 수 있다. 그렇지 않으면 기다리는 목록에서 뺄 길이 없다.
            let reject = button("no", "folio://action/dismiss/\(m.id)/\(i)", String(localized: .claudeProposalDismiss))
            let ends =
                p.applied == true
                ? #"<span class="done">\#(String(localized: .claudeProposalApplied))</span>"#
                : running
                    ? #"<span class="busy" style="\#(wait(Theme.Motion.spinnerDelay))">\#(String(localized: .claudeProposalApplying))</span>"#
                        + (ref == firstRunning ? stop(m.id) : "")
                    : dismissed
                        ? #"<span class="off">\#(String(localized: .claudeProposalDismissed))</span>"#
                            + button("undo", "folio://action/restore/\(m.id)/\(i)", String(localized: .claudeProposalRestore))
                        : replaced
                            ? #"<span class="off">\#(String(localized: .claudeProposalSuperseded))</span>"#
                            : reject
                                + (line.refusal.map { _ in
                                    #"<span class="off">\#(String(localized: .claudeProposalUnavailable))</span>"#
                                }
                                    ?? button("yes", "folio://action/apply/\(m.id)/\(i)", String(localized: .claudeProposalApply)))
            let why = p.applied == true || running || replaced || dismissed ? nil : line.refusal ?? p.failure
            let reason = why.map { #"<span class="why">\#(escape($0))</span>"# } ?? ""
            let change = replaced || dismissed ? "" : line.change.map { changeHTML($0, open: openChanges) } ?? ""
            // 단추는 바뀌는 내용 뒤에 둔다. 카드의 격자가 이 순서로 자리를 정해 단추가 늘 오른쪽 아래에 온다.
            return
                #"<div class="proposal\#(dismissed ? " dismissed" : "")"><div class="what">\#(escape(line.text))\#(reason)</div>\#(change)<span class="buttons">\#(ends)</span></div>"#
        }
        // 앞의 답에 남은 제안은 대화가 길어지면 한참 위에 있다. 승인도 거절도 하지 않은 것은 대화 끝에 다시 보여, 올라가
        // 찾지 않고 고르게 한다. 마지막 답의 제안은 이미 끝에 있으므로 뺀다.
        let ending = chat.messages.last.flatMap { $0.role == .assistant ? $0.id : nil }
        let earlier = chat.messages.filter { $0.id != ending }.flatMap { m in
            (m.proposals ?? []).enumerated().compactMap { i, p -> String? in
                let ref = ProposalRef(message: m.id, index: i)
                guard p.applied != true, p.dismissed != true, !superseded.contains(ref) else { return nil }
                return card(m, i, p)
            }
        }
        let carried =
            earlier.isEmpty
            ? nil
            : #"<div class="msg assistant carried" data-id="carried"><div class="label">\#(escape(String(localized: .claudeWaitingCarried(earlier.count))))</div>\#(earlier.joined())</div>"#
        let messages =
            (writing.map { [$0] } ?? []) + (carried.map { [$0] } ?? [])
            + chat.messages.enumerated().reversed().map { index, m in
                let body = render(m.text, callouts)
                switch m.role {
                case .user:
                    // 질문 아래의 단추는 마지막 질문에만 둔다. 모든 말풍선에 두면 대화가 아이콘 줄로 끊긴다.
                    let actions =
                        last?.question.id == m.id
                        ? #"<div class="actions">\#(icon("edit", m.id, .claudeQuestionEdit, editIcon))\#(icon("copy", m.id, .claudeAnswerCopy, copyIcon))</div>"#
                        : ""
                    return #"<div class="msg mine" data-id="\#(m.id)"><div class="user">\#(body)</div>\#(actions)</div>"#
                case .assistant:
                    // 반환 타입을 적어 둔다. 추론에 맡기면 리터럴이 GRDB의 `SQL`이 되고(FolioIndex를 거쳐 그 확장이
                    // 들어온다), 그 `joined()`가 대화에 `SQL(elements: ...)`를 찍는다.
                    let offered = Self.offered(m, superseded: superseded, applying: applying, describe: describe).count
                    let proposals = (m.proposals ?? []).enumerated().map { i, p -> String in card(m, i, p) }.joined()
                    let waiting = (m.proposals ?? []).enumerated().count { i, p in
                        let ref = ProposalRef(message: m.id, index: i)
                        return p.applied != true && p.dismissed != true && !superseded.contains(ref) && !applying.contains(ref)
                    }
                    let dismissAll =
                        waiting < 2
                        ? ""
                        : button("dismiss-all", "folio://action/dismissall/\(m.id)", String(localized: .claudeProposalDismissAll))

                    let applyAll =
                        offered < 2
                        ? ""
                        : button("apply-all", "folio://action/applyall/\(m.id)", String(localized: .claudeProposalApplyAll(offered)))
                    let sent = index > 0 && chat.messages[index - 1].role == .user ? chat.messages[index - 1].context : []
                    let reads = m.reads ?? []
                    var icons = icon("copy", m.id, .claudeAnswerCopy, copyIcon)
                    if last?.answer.id == m.id { icons += icon("retry", m.id, .claudeAnswerRetry, retryIcon) }
                    if !sent.isEmpty || !reads.isEmpty { icons += icon("context", m.id, .claudeAnswerContext, contextIcon) }
                    let context =
                        shownContext.contains(m.id)
                        ? #"<div class="sent">\#(list(.claudeContextSent, sent))\#(list(.claudeContextRead, reads))</div>"# : ""
                    // 복사와 "모두 적용"을 한 줄에 둔다. 따로 두면 오른쪽 단추 아래 왼쪽에 아이콘 하나가 떨어져 보인다.
                    return #"""
                        <div class="msg assistant" data-id="\#(m.id)">\#(body)\#(proposals)<div class="actions">\#
                        <span class="icons">\#(icons)</span><span class="ends">\#(dismissAll)\#(applyAll)</span></div>\#(context)</div>
                        """#
                }
            }
        return "<style>\(css)</style><div class=\"chat edge-fade\">\(messages.joined())</div>"
    }

    // 단추의 그림이다. 웹 페이지 안이라 SF Symbol을 쓸 수 없다.
    static func picture(_ shapes: String) -> String {
        #"<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">"#
            + shapes + "</svg>"
    }

    static let copyIcon = picture(
        #"<rect x="5.5" y="5.5" width="9" height="9" rx="1.5"/><path d="M3.5 10.5H3A1.5 1.5 0 0 1 1.5 9V3A1.5 1.5 0 0 1 3 1.5h6A1.5 1.5 0 0 1 10.5 3v.5"/>"#
    )
    static let retryIcon = picture(#"<path d="M13.5 8a5.5 5.5 0 1 1-1.61-3.89"/><path d="M13.5 2v3.5H10"/>"#)
    static let editIcon = picture(#"<path d="M10.5 2.5l3 3-8 8-3.5.5.5-3.5z"/><path d="M9 4l3 3"/>"#)
    static let contextIcon = picture(#"<path d="M3 4.5h10M3 8h10M3 11.5h6"/>"#)
    static let chevronIcon = picture(#"<path d="M6 3.5l4.5 4.5L6 12.5"/>"#)

    // 아이콘 줄은 말풍선이나 답에서 10px 아래에 선다. 오른쪽에 알약 단추가 있으면 줄이 그만큼 높아져 가운데에 선 아이콘이
    // 내려가므로 그 줄만 위 여백을 줄인다. 그러지 않으면 답 아래의 아이콘이 내 말풍선 아래의 것보다 멀어 보인다.
    // 대화는 유리 패널 위에 놓인다. 웹 페이지는 `\.onGlass`를 받지 못하므로, 노트 CSS의 불투명한 채움(`--fill`,
    // `--code-fill`)을 여기서 글자색 wash로 바꿔 네이티브 구성 요소와 같은 규칙을 따르게 한다. 내 말풍선은 과목색으로 채우고
    // 그 안의 변수를 흰 글자 기준으로 다시 정한다. 변수는 선언한 요소에서 계산되어 내려가기 때문이다. 과목색 채움은 내 말풍선만
    // 쓴다. 단추까지 채우면 오른쪽에 붙은 "모두 적용"이 말풍선처럼 보인다.
    // 바뀐 줄 상자의 테두리는 `::after`로 줄 위에 그린다. 상자에 그리면 색을 깐 줄이 양옆의 테두리를 덮는다.
    // 제안 카드는 두 칸 격자다. 단추는 오른쪽 칸에서 앞 요소 옆의 빈 줄에 놓인다. 바뀌는 내용이 없으면 글의 마지막 줄 옆,
    // 접혀 있으면 접는 줄 옆이고, 펼치면 바뀌는 내용이 두 칸을 다 써서 단추가 그 아랫줄로 내려간다.
    static let css: String = {
        func mix(_ color: String, _ opacity: Double) -> String {
            "color-mix(in srgb, var(--\(color)) \(Int((opacity * 100).rounded()))%, transparent)"
        }
        let wash = mix("text", Theme.Opacity.wash), tint = mix("accent", Theme.Opacity.tint)
        let bubble = mix("accent", Theme.Opacity.bubble)
        return """
            :root { font-size: 14px; } html, body.note { height: 100%; margin: 0; padding: 0; max-width: none; overflow: hidden; --body: 14px; }
            .chat { --wash: \(wash); --fill: var(--wash); --code-fill: var(--wash);
              box-sizing: border-box; height: 100vh; overflow-y: auto; display: flex; flex-direction: column-reverse; gap: 14px; padding: 14px 16px; }
            .msg > :first-child, .user > :first-child { margin-top: 0; } .msg > :last-child, .user > :last-child { margin-bottom: 0; }
            .msg h1 { font-size: 19px; } .msg h2 { font-size: 16px; margin-top: 18px; }
            .mine { display: flex; flex-direction: column; align-items: flex-end; }
            .user { max-width: 85%; padding: 8px 12px; border-radius: 14px; background: \(bubble); }
            .actions { display: flex; align-items: center; justify-content: space-between; margin-top: 10px; }
            .actions:has(.ends a) { margin-top: 6px; }
            .actions .icons, .mine .actions { display: flex; gap: 2px; }
            .mine .actions { justify-content: flex-end; margin-top: 10px; }
            .actions a.icon { display: inline-flex; padding: 6px; margin: -6px 0; border-radius: 8px; color: var(--text-3); background-image: none; }
            .sent { margin-top: 10px; padding: 8px 12px; border-radius: 12px; background: var(--wash); font-size: 12px; color: var(--text-2); }
            .carried .label { font-size: 12px; color: var(--text-3); }
            .sent .label { color: var(--text-3); } .sent .label:not(:first-child) { margin-top: 8px; }
            .sent ul { margin: 4px 0 0; padding-left: 16px; } .sent li { margin: 2px 0; }
            .actions a.icon:hover { color: var(--text); background: var(--wash); background-image: none; border-radius: 8px; }
            .actions svg { display: block; width: 14px; height: 14px; }
            .proposal { display: grid; grid-template-columns: 1fr auto; gap: 8px 12px; align-items: center; margin-top: 8px;
              padding: 8px 12px; border-radius: 12px; background: var(--wash); font-size: 13px; }
            .proposal > .what, .proposal > .change, .proposal > .why { grid-column: 1; }
            .proposal:has(> .change, > .why) > .what, .proposal > .change[open] { grid-column: 1 / -1; }
            .proposal > .buttons { grid-column: 2; }
            .proposal > .what, .proposal > .buttons { align-self: last baseline; }
            .proposal .off, .proposal .done { color: var(--text-3); cursor: default; font-size: 12px; white-space: nowrap; }
            .proposal .busy { color: var(--text-2); cursor: default; font-size: 12px; white-space: nowrap; }
            .proposal .busy::before { content: ""; display: inline-block; box-sizing: border-box; width: 12px; height: 12px;
              margin-right: 6px; vertical-align: -2px; border-radius: 50%; border: 2px solid var(--wash);
              border-top-color: var(--text-2); animation: turn 0.8s linear infinite; }
            @keyframes turn { to { transform: rotate(360deg); } }
            @media (prefers-reduced-motion: reduce) { .proposal .busy::before { animation: none; } }
            .proposal .busy, .proposal .buttons a.stop { visibility: hidden; animation: appear 0s linear var(--wait, 0ms) forwards; }
            @keyframes appear { to { visibility: visible; } }
            .proposal .buttons a.disabled, .actions .ends a.disabled { opacity: \(Theme.Opacity.disabled); cursor: default; pointer-events: none; }
            .proposal .buttons, .actions .ends { display: flex; align-items: baseline; gap: 6px; white-space: nowrap; }
            .proposal .buttons a, .actions .ends a { display: inline-block; padding: 4px 12px; border-radius: 999px;
              font-size: 12px; font-weight: 600; white-space: nowrap; background-image: none; }
            .proposal .buttons a.yes, .actions a.apply-all { background-color: \(tint); color: var(--accent-ink); }
            .proposal .buttons a.no, .proposal .buttons a.undo, .proposal .buttons a.stop, .actions a.dismiss-all {
              background-color: var(--wash); color: var(--text-2); }
            .proposal .buttons a:hover, .actions .ends a:hover { background-image: none; border-radius: 999px; filter: brightness(0.94); }
            .proposal.dismissed .what { color: var(--text-3); text-decoration: line-through; }
            .proposal .why { display: block; margin-top: 4px; font-size: 12px; color: var(--text-3); }
            .proposal > .why { margin-top: 0; }
            .change summary { display: flex; align-items: center; gap: 4px; list-style: none; font-size: 12px; color: var(--text-2);
              cursor: default; }
            .change summary::-webkit-details-marker { display: none; }
            .change summary:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; border-radius: 4px; }
            .change summary svg { width: 12px; height: 12px; color: var(--text-3); transition: transform 0.15s ease-out; }
            .change[open] summary svg { transform: rotate(90deg); }
            .change .stat { display: inline-flex; gap: 6px; margin-left: 4px; font: 600 11px/1 ui-monospace, SFMono-Regular, Menlo, monospace; }
            .change .plus, .diff .add .sign { color: var(--c-example); }
            .change .minus, .diff .del .sign { color: var(--c-danger); }
            .diff, .figure { margin-top: 8px; border-radius: 8px; background: color-mix(in srgb, var(--card) 72%, transparent); }
            .figure { box-shadow: inset 0 0 0 1px var(--line-soft); }
            .diff { position: relative; padding: 4px 0; overflow: hidden; font: 12px/1.5 ui-monospace, SFMono-Regular, Menlo, monospace; }
            .diff::after { content: ""; position: absolute; inset: 0; border-radius: inherit; box-shadow: inset 0 0 0 1px var(--line-soft);
              pointer-events: none; }
            .diff .l { display: grid; grid-template-columns: 24px 1fr; padding-right: 8px; }
            .diff .sign { text-align: center; font-weight: 600; color: var(--text-3); -webkit-user-select: none; user-select: none; }
            .diff .t { min-width: 0; min-height: 18px; white-space: pre-wrap; overflow-wrap: anywhere; }
            .diff .add { background: color-mix(in srgb, var(--c-example) 12%, transparent); }
            .diff .del { background: color-mix(in srgb, var(--c-danger) 10%, transparent); }
            .diff .x { border-radius: 2px; background: color-mix(in srgb, var(--c-example) 32%, transparent); }
            .diff .del .x { background: color-mix(in srgb, var(--c-danger) 28%, transparent); }
            .diff .skip, .diff .label { padding: 4px 8px; font: 11px/1.5 -apple-system, sans-serif; color: var(--text-3); }
            .diff .skip { display: flex; align-items: center; gap: 8px; }
            .diff .skip::before, .diff .skip::after { content: ""; flex: 1; height: 1px; background: var(--line-soft); }
            .diff .gap { height: 1px; margin: 4px 0; background: var(--line-soft); }
            .figure { padding: 8px; }
            @media (prefers-reduced-motion: reduce) { .change summary svg { transition: none; } }
            .figure img { display: block; max-width: 100%; max-height: 240px; margin: 0 auto; }
            @media (pointer: coarse) {
              .actions .icons, .mine .actions { gap: 0; }
              .actions a.icon { padding: 14px; margin: -14px 0; }
              .proposal .buttons a, .actions .ends a { padding: 14px 16px; }
              .change summary { min-height: 44px; }
              .change[open] summary { margin-bottom: -8px; }
            }
            """
    }()

    // 기호는 글과 다른 칸에 두고 고르지 못하게 한다. 그래야 줄을 복사했을 때 `+`와 `-`가 따라오지 않는다. 색만으로 더한 줄과
    // 지운 줄을 가르지 않도록 기호는 남긴다.
    static func changeHTML(_ change: ProposalLine.Change, open: Bool = false) -> String {
        var rows: [String] = []
        var added = 0, removed = 0
        func text(_ text: String, _ changed: Range<Int>?) -> String {
            guard let changed, !changed.isEmpty else { return escape(text) }
            let letters = Array(text)
            return escape(String(letters[..<changed.lowerBound])) + #"<span class="x">"# + escape(String(letters[changed])) + "</span>"
                + escape(String(letters[changed.upperBound...]))
        }
        func line(_ kind: String, _ sign: String, _ body: String, _ changed: Range<Int>? = nil) {
            rows.append(#"<div class="l \#(kind)"><span class="sign">\#(sign)</span><span class="t">\#(text(body, changed))</span></div>"#)
        }
        func draw(_ lines: [TextDiff.Line]) {
            for row in TextDiff.rows(lines) {
                switch row.line {
                case .same(let s): line("same", "", s)
                case .removed(let s):
                    line("del", "−", s, row.changed)
                    removed += 1
                case .added(let s):
                    line("add", "+", s, row.changed)
                    added += 1
                case .skipped(let n): rows.append(#"<div class="skip">\#(String(localized: .claudeProposalSkipped(n)))</div>"#)
                }
            }
        }

        switch change {
        case .figure(let svg):
            return figureHTML(svg)
        case .rewrite(let lines):
            guard !lines.isEmpty else {
                return #"<div class="why">\#(String(localized: .claudeProposalNoChanges))</div>"#
            }
            draw(lines)
        case .edit(let replacements, let append):
            for (i, r) in replacements.enumerated() {
                if i > 0 { rows.append(#"<div class="gap"></div>"#) }
                draw(TextDiff.full(from: TextDiff.split(r.old), to: TextDiff.split(r.new)))
            }
            if let append {
                if !replacements.isEmpty { rows.append(#"<div class="gap"></div>"#) }
                rows.append(#"<div class="label">\#(String(localized: .claudeProposalAppended))</div>"#)
                draw(TextDiff.split(append).map { .added($0) })
            }
        }

        func count(_ kind: String, _ sign: String, _ n: Int, _ label: LocalizedStringResource) -> String {
            let label = escape(String(localized: label))
            return n == 0 ? "" : #"<span class="\#(kind)" title="\#(label)" aria-label="\#(label)">\#(sign)\#(n)</span>"#
        }
        let stat =
            #"<span class="stat">"# + count("plus", "+", added, .claudeProposalLinesAdded(added))
            + count("minus", "−", removed, .claudeProposalLinesRemoved(removed)) + "</span>"
        return
            #"<details class="change"\#(open ? " open" : "")>\#(summary(.claudeProposalChanges, stat))<div class="diff">\#(rows.joined())</div></details>"#
    }

    // 접고 펴는 줄이다. 브라우저의 기본 삼각형은 글자라서 크기와 색이 옆의 아이콘과 맞지 않는다.
    static func summary(_ label: LocalizedStringResource, _ trailing: String = "") -> String {
        #"<summary>\#(chevronIcon)<span>\#(escape(String(localized: label)))</span>\#(trailing)</summary>"#
    }

    // `<img>` 안의 SVG는 페이지의 모양을 따르므로 패널이 다크일 때 그림 스타일의 다크 규칙이 보인다. 그 안에서는 스크립트를 돌리지
    // 않고 아무것도 불러오지 않는다.
    static func figureHTML(_ svg: String) -> String {
        let data = Data(svg.utf8).base64EncodedString()
        return
            #"<details class="change" open>\#(summary(.claudeProposalFigure))<div class="figure"><img src="data:image/svg+xml;base64,\#(data)" alt=""></div></details>"#
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
