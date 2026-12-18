import FolioAI
import FolioDomain
import FolioStorage
import SwiftUI

// 글은 패널이 아니라 여기서만 읽는다. 패널이 읽으면 입력할 때마다 대화가 다시 그려진다.
struct ChatComposer: View {
    @Bindable var model: ClaudeModel
    let course: LoadedCourse?
    let close: () -> Void
    @Environment(\.screenRequests) private var requests
    @Environment(\.accent) private var accent
    @FocusState private var focused: Bool
    #if os(macOS)
    @State private var keyMonitor: Any?
    #endif

    var question: String { model.draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let enabled = model.hasKey && !model.needsModel, sending = model.sending
        VStack(spacing: 0) {
            if model.editing != nil { editingTab }
            // 글은 왼쪽과 위아래에서 같은 거리를 둔다. 오른쪽은 단추의 원이 위아래와 같은 간격을 두도록 그보다 좁다.
            field(enabled: enabled, sending: sending)
                .padding(.leading, Theme.Space.m)
                .padding(.trailing, Theme.Space.s)
                .padding(.vertical, Theme.Space.m)
                .floatingGlass()
        }
        // 접으면 바깥 패널이 없으므로 여백도 두지 않는다.
        .padding(model.compact ? 0 : Theme.Space.m)
        // 터치 기기에서는 포커스를 주지 않는다. 패널을 열자마자 화면 키보드가 올라와 보던 내용을 가린다.
        #if os(macOS)
        // 바깥 요청으로 연 패널은 키보드를 가져가지 않는다. 화면을 확인하는 동안 사용자가 다른 앱에 치던 글이 여기로 들어온다.
        .onAppear { focused = enabled && !requests.contains(.claude) }
        #endif
        .onChange(of: model.editing) { _, editing in if editing != nil, !requests.contains(.claude) { focused = true } }
        .onChange(of: model.voice.text) { _, _ in model.heard() }
        .onDisappear { Task { await model.voice.stop() } }
        // 낱말 처음에 `@`를 치면 맥락에 더할 것을 고르는 목록을 연다. 그 `@`는 글에 남기지 않는다.
        .onChange(of: model.draft) { old, new in
            guard new.count == old.count + 1, new.hasSuffix("@"), new.hasPrefix(old), old.last.map(\.isWhitespace) ?? true else { return }
            model.draft = old
            model.adding = true
        }
        // iPad와 iPhone은 그림을 끌어다 놓아 더한다. 글 칸의 붙여넣기를 가로챌 길이 없다.
        #if os(macOS)
        .onChange(of: focused, initial: true) { _, focused in watchKeys(focused) }
        .onDisappear { watchKeys(false) }
        #endif
    }

    #if os(macOS)
    // 글 칸이 제대로 받지 못하는 키를 글 칸에 닿기 전에 받는다. 글 칸은 그림 붙여넣기를 받지 않고 버리므로, 클립보드에
    // 그림만 있는지 보고 맥락에 더한다. ⇧Return은 줄을 바꾸는 키로 바꿔 보낸다.
    func watchKeys(_ on: Bool) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        guard on else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [model] event in
            switch ComposerKey(event) {
            case .paste: return MainActor.assumeIsolated { model.pasteImage() } ? nil : event
            case .lineBreak: return ComposerKey.lineBreak(from: event) ?? event
            case nil: return event
            }
        }
    }
    #endif

    // 입력 칸은 건드리지 않고 그 위에 얹힌 띠로 보인다. 입력 칸보다 조금 좁고 아래 모서리가 각져서 입력 칸에 붙은 것으로 읽힌다.
    var editingTab: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "pencil").font(Theme.Glyph.regular).foregroundStyle(Theme.Palette.textTertiary).accessibilityHidden(true)
            Caption(String(localized: .claudeEditing))
            Spacer(minLength: 0)
            Button {
                model.cancelEditing()
            } label: {
                Image(systemName: "xmark").font(Theme.Glyph.small.weight(.semibold)).accessibilityLabel(Text(.claudeEditingCancel))
            }
            .buttonStyle(.ghost)
            .help(Text(.claudeEditingCancel))
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .surface(
            Theme.Palette.fill, in: UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.block, topTrailingRadius: Theme.Radius.block)
        )
        .padding(.horizontal, Theme.Space.m)
    }

    // Esc는 고치는 중이면 고치기를 그만두고, 아니면 패널을 닫는다.
    func escape() {
        if model.editing != nil { model.cancelEditing() } else { close() }
    }

    func field(enabled: Bool, sending: Bool) -> some View {
        // 입력 칸은 두 줄이다. 윗줄은 글이고, 아랫줄 왼쪽에 이 대화의 모델, 오른쪽에 답의 사용량과 단추를 둔다. 단추를 글 옆에 두면
        // 모델과 사용량을 둘 자리가 없다.
        // 아랫줄의 단추는 높이를 아이콘 크기로 둔다. 작은 툴바 단추의 호버 원은 28pt라 줄의 높이에 들어가면 아이콘 아래에 빈 자리가
        // 생겨, 칸의 아래 여백이 위보다 커진다. 원은 칸의 세로 여백으로 넘쳐 그린다.
        // 단추는 모두 같은 크기의 선 아이콘이고 호버 배경은 원이다(작은 툴바 단추). 보내기만 채운 원으로 크게 두면 옆의
        // 마이크가 어느 크기든 어색해 보이고, 아이콘 모양을 따르는 배경은 가로로 긴 보내기에서 길쭉해진다.
        // 두 줄 사이는 단추의 호버 원이 위로 넘쳐도 글에 닿지 않을 만큼 둔다.
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            TextField(String(localized: enabled ? .claudeAsk : .claudeAskDisabled), text: $model.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...8)
                .focused($focused)
                .onSubmit(submit)
                .disabled(!enabled)
                #if os(macOS)
            .onExitCommand(perform: escape)
                #else
            .onKeyPress(.escape) {
                escape()
                return .handled
            }
                #endif
            HStack(spacing: Theme.Space.xs) {
                if model.compact {
                    Button {
                        model.compact = false
                    } label: {
                        Image(systemName: "chevron.up").font(Theme.Glyph.field).accessibilityLabel(Text(.claudeExpand))
                    }
                    .buttonStyle(.toolbar).controlSize(.small)
                    .frame(height: Theme.Size.smallIcon)
                    .help(Text(.claudeExpand))
                }
                modelMenu(sending: sending)
                Spacer(minLength: 0)
                if let spent = model.spent { cost(spent) }
                Button {
                    Task { await model.toggleVoice(course: course) }
                } label: {
                    Image(systemName: model.voice.state == .listening ? "mic.fill" : "mic").font(Theme.Glyph.field)
                        .foregroundStyle(model.voice.state == .idle ? Theme.Palette.chromeIcon : accent.ink)
                        .symbolEffect(.pulse, isActive: model.voice.state != .idle)
                }
                .buttonStyle(.toolbar).controlSize(.small)
                .frame(height: Theme.Size.smallIcon)
                .disabled(!enabled || model.voice.state == .preparing || model.voice.state == .refining)
                .help(Text(model.voice.state == .listening ? .claudeVoiceStop : .claudeVoiceStart))
                .accessibilityLabel(Text(model.voice.state == .listening ? .claudeVoiceStop : .claudeVoiceStart))
                Button {
                    if sending { model.stop() } else { submit() }
                } label: {
                    Image(systemName: sending ? "stop.fill" : "return").font(Theme.Glyph.field)
                        .accessibilityLabel(Text(sending ? .claudeStop : .claudeSend))
                }
                .buttonStyle(.toolbar).controlSize(.small)
                .frame(height: Theme.Size.smallIcon)
                .disabled(!enabled || (!sending && question.isEmpty))
                .help(Text(sending ? .claudeStop : .claudeSend))
            }
        }
    }

    // 이 대화의 모델이다. 설정의 기본값과 다르면 과목 색으로 보인다. 답하는 동안에는 바꾸지 않는다.
    func modelMenu(sending: Bool) -> some View {
        ModelMenu(
            selection: Binding(get: { model.chatModel }, set: { model.chooseModel($0, course: course) }), options: model.modelOptions,
            placeholder: String(localized: .modelPick),
            reset: model.defaultModel.isEmpty ? nil : (String(localized: .claudeModelReset(model.defaultModelName)), model.defaultModel),
            tinted: model.overridesModel, compact: true
        )
        .tint(accent.ink)
        .accessibilityLabel(Text(.claudeModelMenu(model.chatModelName)))
        .disabled(sending)
        .help(Text(.claudeModelHelp))
    }

    // 고리는 상한까지 얼마나 썼는지다. 상한에 닿으면 경고 색이 된다.
    func cost(_ spent: Int) -> some View {
        let (used, cap) = (Usage.text(spent), Usage.text(model.cap))
        return HStack(spacing: Theme.Space.xs) {
            // macOS의 작은 원형 ProgressView는 tint를 따르지 않고 회색 원으로 그려져서 상한의 경고 색을 보일 수 없다.
            ZStack {
                Circle().stroke(Theme.Palette.fill, lineWidth: Theme.Size.line)
                Circle().trim(from: 0, to: model.cap > 0 ? min(1, Double(spent) / Double(model.cap)) : 1)
                    .stroke(
                        spent >= model.cap ? Theme.Palette.warning : accent.color,
                        style: StrokeStyle(lineWidth: Theme.Size.line, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            .padding(Theme.Size.line)
            .frame(width: Theme.Size.smallIcon, height: Theme.Size.smallIcon)
            Text(.claudeCost(used, cap)).monospacedDigit().lineLimit(1)
        }
        .font(Theme.Typeface.caption)
        .foregroundStyle(Theme.Palette.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.claudeCostHelp(used, cap)))
    }

    func submit() {
        guard model.hasKey, !model.needsModel, !model.sending, !question.isEmpty else { return }
        model.send(question, course: course)
    }
}
