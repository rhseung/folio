import FolioAI
import FolioDomain
import FolioStorage
import SwiftUI

extension EnvironmentValues {
    // 맥락을 싣고 패널을 연다. 요청에 글이 있으면 패널이 새 대화로 바로 보낸다.
    @Entry var askClaude: (@MainActor (ContextAsk) -> Void)?
    // 화면이 지금 고른 글을 알린다. 고른 것이 없어지면 nil을 보낸다. 어느 칸의 무엇인지는 칸 줄이 붙인다.
    @Entry var selectClaude: (@MainActor (String?) -> Void)?
    // 패널을 연다. 터치에서는 고른 글의 메뉴에 "Claude에게 묻기"를 두어 이것을 부른다. 고른 글은 이미 맥락에 실려 있다.
    @Entry var openClaude: (@MainActor () -> Void)?
}

struct ClaudePanel: View {
    // 모델은 패널이 만들지 않고 탭이 과목마다 들고 있다(`ClaudeModels`). 패널을 닫으면 뷰가 사라지므로, 여기서 만들면 쓰던
    // 글과 고른 대화, 더한 맥락, 쓰고 있던 답이 함께 사라진다.
    let model: ClaudeModel
    @Environment(\.accent) private var accent
    @Environment(\.showSettings) private var showSettings
    @Environment(\.screenRequests) private var requests
    @Environment(\.phoneShell) private var phone
    @FocusState private var renaming: Bool
    // 과목이 없으면 과목 밖 대화다(오늘, 성적 같은 화면에서 연 패널).
    let course: LoadedCourse?
    let openNote: UUID?
    var alsoOpen: [UUID] = []
    var panes: ContextItem?
    var selection: ContextItem?
    @Binding var incoming: ContextAsk?
    let showNote: (UUID) -> Void
    let close: () -> Void

    var body: some View {
        let built = model.built(course)
        // 시트에는 접어서 남길 자리가 없다. 다른 폭에서 접어 둔 대화도 펼쳐 보인다.
        let compact = model.compact && !phone
        VStack(spacing: 0) {
            if !compact {
                header
                contextList(built)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.bottom, Theme.Space.m)
                Theme.Palette.lineSoft.frame(height: 1)
                conversation
            }
            if !compact, model.sending || model.status != nil { statusLine }
            ChatComposer(model: model, course: course, close: close)
        }
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.text)
        .task(id: course?.id) {
            model.load(course)
            if requests.contains(.latestChat), model.chatID == nil { model.select(model.chats.first?.model.id) }
        }
        .task(id: [openNote] + alsoOpen.map(Optional.some)) { model.loadOpenNote(openNote, alsoOpen: alsoOpen, course: course) }
        .onChange(of: panes, initial: true) { _, panes in model.panes = panes }
        .onChange(of: selection, initial: true) { _, selection in model.pick(selection) }
        .onChange(of: requests) { _, requests in model.follow(requests) }
        .dropDestination(for: URL.self) { urls, _ in model.attach(urls, course: course) }
        .onChange(of: incoming, initial: true) { _, ask in
            guard let ask else { return }
            model.take(ask, course: course)
            incoming = nil
        }
        .confirmationDialog(
            String(localized: .claudeChatDeleteConfirm(model.chat?.title ?? "")),
            isPresented: Binding(get: { model.removing }, set: { model.removing = $0 }), titleVisibility: .visible
        ) {
            Button(.commonDelete, role: .destructive) { model.removeChat(course: course) }
        }
        .confirmationDialog(
            model.confirming?.question ?? "",
            isPresented: Binding(get: { model.confirming != nil }, set: { if !$0 { model.confirming = nil } }),
            titleVisibility: .visible, presenting: model.confirming
        ) { pending in
            Button(.claudeProposalApply, role: .destructive) { model.confirm(pending, course: course) }
        }
    }

    var header: some View {
        HStack(spacing: Theme.Space.s) {
            if model.renaming != nil { renameField } else { chatPicker }
        }
        .padding(Theme.Space.m)
    }

    @ViewBuilder var chatPicker: some View {
        Combobox(selection: Binding(get: { model.chatID }, set: { model.select($0) }), options: model.chatOptions)
        Spacer()
        if model.chat != nil {
            Menu {
                Button(.claudeChatRename, systemImage: "pencil") { model.startRenaming() }
                Button(.commonDelete, systemImage: "trash", role: .destructive) { model.removing = true }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: Theme.Size.smallIcon, height: Theme.Size.smallIcon).contentShape(.rect)
                    .accessibilityLabel(Text(.claudeChatMenu))
            }
            .menuButton(indicator: .hidden)
            .disabled(model.sending)
            .help(Text(.claudeChatMenu))
        }
        Button {
            model.select(nil)
        } label: {
            Image(systemName: "square.and.pencil").accessibilityLabel(Text(.claudeNewChat))
        }
        .buttonStyle(.ghost)
        .help(Text(.claudeNewChat))
        if !phone {
            Button {
                model.compact = true
            } label: {
                Image(systemName: "chevron.down").accessibilityLabel(Text(.claudeCollapse))
            }
            .buttonStyle(.ghost)
            .help(Text(.claudeCollapse))
        }
    }

    // 이름은 머리 줄의 그 자리에서 고친다. Return이나 체크로 저장하고, Esc나 ×로 그만둔다.
    @ViewBuilder var renameField: some View {
        InlineField(String(localized: .claudeChatRename), text: Binding(get: { model.renaming ?? "" }, set: { model.renaming = $0 }))
            .focused($renaming)
            .onSubmit { model.rename(course: course) }
            #if os(macOS)
        .onExitCommand { model.renaming = nil }
            #endif
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(Theme.Inset.control)
            .surface(Theme.Palette.fill, in: .capsule)
            // 바깥 요청으로 연 패널은 키보드를 가져가지 않는다. 화면을 확인하는 동안 사용자가 다른 앱에 치던 글이 여기로 들어온다.
            .onAppear { renaming = !requests.contains(.claude) }
        Button {
            model.rename(course: course)
        } label: {
            Image(systemName: "checkmark")
        }
        .buttonStyle(.ghost)
        .help(Text(.commonSave))
        .accessibilityLabel(Text(.commonSave))
        Button {
            model.renaming = nil
        } label: {
            Image(systemName: "xmark")
        }
        .buttonStyle(.ghost)
        .help(Text(.commonCancel))
        .accessibilityLabel(Text(.commonCancel))
    }

    func contextList(_ built: BuiltContext) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(spacing: Theme.Space.s) {
                Caption(String(localized: .claudeContext))
                Spacer()
                Text(model.tokens(built))
                    .font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).monospacedDigit()
                #if os(iOS)
                PasteButton(supportedContentTypes: [.image]) { providers in model.paste(providers) }
                    .labelStyle(.iconOnly).buttonBorderShape(.capsule).controlSize(.small)
                #endif
                if course != nil { addMenu }
            }
            .padding(.horizontal, Theme.Space.xs)
            .padding(.bottom, Theme.Space.xxs)
            ScrollView {
                VStack(spacing: Theme.Space.xs) {
                    ForEach(built.included + built.dropped) { item in
                        contextRow(item, dropped: built.dropped.contains(item))
                    }
                }
            }
            .overflowFade(.vertical)
            .frame(maxHeight: Theme.Size.popoverList)
            .fixedSize(horizontal: false, vertical: true)
            if !model.removed.isEmpty {
                Button(.claudeContextRestore) { model.removed = [] }
                    .buttonStyle(.ghost).font(Theme.Typeface.caption)
                    .padding(.horizontal, Theme.Space.xs)
            }
        }
    }

    func contextRow(_ item: ContextItem, dropped: Bool) -> some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: Self.symbol(item.tier)).foregroundStyle(Theme.Palette.textTertiary).frame(width: Theme.Size.smallIcon)
                .accessibilityHidden(true)
            Text(item.title).lineLimit(1).truncationMode(.middle).strikethrough(dropped)
            if !item.images.isEmpty {
                Label("\(item.images.count)", systemImage: "photo").labelStyle(.titleAndIcon)
                    .font(Theme.Typeface.caption).monospacedDigit().foregroundStyle(Theme.Palette.textTertiary)
                    .help(Text(.claudeContextImages(item.images.count)))
            }
            Spacer(minLength: Theme.Space.xs)
            Text(dropped ? String(localized: .claudeContextDropped) : ContextBuilder.estimate(item).formatted())
                .font(Theme.Typeface.caption).monospacedDigit()
                .foregroundStyle(dropped ? Theme.Palette.warning : Theme.Palette.textTertiary)
            Button {
                model.remove(item)
            } label: {
                Image(systemName: "xmark").font(Theme.Glyph.small.weight(.semibold))
            }
            .buttonStyle(.ghost)
            .help(Text(.claudeContextRemove))
        }
        .padding(Theme.Inset.listRow)
        .surface(Theme.Palette.card, in: .rect(cornerRadius: Theme.Radius.control))
        .contextMenu { Button(.claudeContextRemove, role: .destructive) { model.remove(item) } }
    }

    var addMenu: some View {
        CommandList(
            options: model.addOptions(course), onSelect: { model.addContext($0, course: course) },
            prompt: String(localized: .claudeAddPrompt), isPresented: Binding(get: { model.adding }, set: { model.adding = $0 })
        ) {
            Button {
                model.adding = true
            } label: {
                Image(systemName: "plus").foregroundStyle(Theme.Palette.textSecondary).accessibilityLabel(Text(.claudeAddHelp))
            }
            .buttonStyle(.ghost)
        }
        .help(Text(.claudeAddHelp))
    }

    @ViewBuilder var conversation: some View {
        if let chat = model.chat, !chat.messages.isEmpty {
            HTMLView(
                body: model.page(chat),
                openNote: { title in if let id = model.noteId(titled: title, course: course) { showNote(id) } },
                onAction: { model.handle($0, course: course) })
        } else {
            VStack(spacing: Theme.Space.s) {
                Image(systemName: model.hasKey ? "sparkle" : "key")
                    .font(Theme.Glyph.large.weight(.semibold))
                    .foregroundStyle(model.hasKey ? accent.ink : Theme.Palette.textTertiary)
                Text(model.hasKey ? (course == nil ? .claudeEmptyTitleGeneral : .claudeEmptyTitle) : .claudeSetupTitle)
                    .font(Theme.Typeface.bodyStrong)
                Text(model.hasKey ? .claudeEmptyDetail : .claudeSetupDetail)
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .multilineTextAlignment(.center)
                if !model.hasKey { Button(.claudeOpenSettings) { showSettings(.claude) }.padding(.top, Theme.Space.xs) }
                if model.hasKey, !model.recentChats.isEmpty { recentChats }
            }
            .padding(Theme.Space.xl)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    var recentChats: some View {
        VStack(spacing: Theme.Space.xs) {
            Caption(String(localized: .claudeRecent))
            ForEach(model.recentChats) { chat in
                Button(chat.label) { model.select(chat.id) }.buttonStyle(.ghost)
            }
        }
        .padding(.top, Theme.Space.m)
    }

    var statusLine: some View {
        HStack(spacing: Theme.Space.s) {
            if model.sending {
                ProgressView().controlSize(.small)
                Text(model.progress).lineLimit(1).truncationMode(.middle)
            } else if let status = model.status {
                Text(status)
            }
            Spacer(minLength: 0)
            if let failed = model.failed, !model.sending {
                Button(.claudeResend) { model.send(failed, course: course) }.buttonStyle(.ghost)
            }
        }
        .font(Theme.Typeface.caption)
        .foregroundStyle(model.statusIsError ? Theme.Palette.danger : Theme.Palette.textSecondary)
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
    }

    static func symbol(_ tier: ContextItem.Tier) -> String {
        switch tier {
        case .courseSummary: "book.closed"
        case .userRules: "list.bullet.rectangle"
        case .focus: "doc.text"
        case .related: "paperclip"
        case .search: "magnifyingglass"
        }
    }
}
