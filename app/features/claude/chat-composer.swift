import FolioAI
import FolioDomain
import FolioStorage
import SwiftUI

// 글은 패널이 아니라 여기서만 읽는다. 패널이 읽으면 입력할 때마다 대화가 다시 그려진다.
struct ChatComposer: View {
    @Bindable var model: ClaudeModel
    let course: LoadedCourse?
    let close: () -> Void
    @FocusState private var focused: Bool
    #if os(macOS)
    @State private var pasteMonitor: Any?
    #endif

    var question: String { model.draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let enabled = model.hasKey, sending = model.sending
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if model.editing != nil {
                HStack(spacing: Theme.Space.s) {
                    Caption(String(localized: .claudeEditing))
                    Spacer(minLength: 0)
                    Button {
                        model.cancelEditing()
                    } label: {
                        Image(systemName: "xmark").font(Theme.Glyph.small.weight(.semibold))
                    }
                    .buttonStyle(.ghost)
                    .help(Text(.claudeEditingCancel))
                    .accessibilityLabel(Text(.claudeEditingCancel))
                }
            }
            field(enabled: enabled, sending: sending)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.l)
        .floatingGlass()
        .padding(Theme.Space.m)
        // 터치 기기에서는 포커스를 주지 않는다. 패널을 열자마자 화면 키보드가 올라와 보던 내용을 가린다.
        #if os(macOS)
        .onAppear { focused = enabled }
        #endif
        .onChange(of: model.editing) { _, editing in if editing != nil { focused = true } }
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
        .onChange(of: focused, initial: true) { _, focused in watchPaste(focused) }
        .onDisappear { watchPaste(false) }
        #endif
    }

    #if os(macOS)
    // 글 칸은 그림 붙여넣기를 받지 않고 버린다. 키가 글 칸에 닿기 전에 클립보드에 그림만 있는지 보고 맥락에 더한다.
    func watchPaste(_ on: Bool) {
        if let pasteMonitor { NSEvent.removeMonitor(pasteMonitor) }
        pasteMonitor = nil
        guard on else { return }
        pasteMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [model] event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "v"
            else { return event }
            return MainActor.assumeIsolated { model.pasteImage() } ? nil : event
        }
    }
    #endif

    // Esc는 고치는 중이면 고치기를 그만두고, 아니면 패널을 닫는다.
    func escape() {
        if model.editing != nil { model.cancelEditing() } else { close() }
    }

    func field(enabled: Bool, sending: Bool) -> some View {
        // 마지막 baseline에 맞추므로 긴 글은 위로 자라고 버튼은 마지막 줄 옆에 남는다. 버튼의 중심은 그 baseline보다
        // 4.5pt 위, 즉 13pt 한글 줄의 가운데에 있다. 이미지의 아래 끝에 맞추면 글이 2-3pt 아래로 처졌다.
        HStack(alignment: .lastTextBaseline, spacing: Theme.Space.s) {
            if model.compact {
                Button {
                    model.compact = false
                } label: {
                    Image(systemName: "chevron.up").font(Theme.Glyph.line).accessibilityLabel(Text(.claudeExpand))
                }
                .buttonStyle(.ghost)
                .help(Text(.claudeExpand))
                .frame(height: 0)
                .alignmentGuide(.lastTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
            }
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
            Button {
                Task { await model.toggleVoice(course: course) }
            } label: {
                Image(systemName: model.voice.state == .listening ? "mic.fill" : "mic").font(Theme.Glyph.line)
                    .symbolEffect(.pulse, isActive: model.voice.state != .idle)
            }
            .buttonStyle(.ghost)
            .disabled(!enabled || model.voice.state == .preparing)
            .help(Text(model.voice.state == .listening ? .claudeVoiceStop : .claudeVoiceStart))
            .accessibilityLabel(Text(model.voice.state == .listening ? .claudeVoiceStop : .claudeVoiceStart))
            .frame(height: 0)
            .alignmentGuide(.lastTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
            Button {
                if sending { model.stop() } else { submit() }
            } label: {
                Image(systemName: sending ? "stop.circle.fill" : "arrow.up.circle.fill").font(Theme.Glyph.large)
            }
            .buttonStyle(.ghost)
            .disabled(!enabled || (!sending && question.isEmpty))
            .help(Text(sending ? .claudeStop : .claudeSend))
            // 버튼은 글 한 줄보다 크다. 줄의 높이에 들어가면 마지막 줄 아래로만 나와, 글이 여러 줄일 때 아래 여백이 위보다
            // 커진다. 높이를 0으로 두어 줄의 높이는 글이 정하고, 버튼의 자리는 아래의 세로 여백이 낸다.
            .frame(height: 0)
            .alignmentGuide(.lastTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
        }
    }

    func submit() {
        guard model.hasKey, !model.sending, !question.isEmpty else { return }
        model.send(question, course: course)
    }
}
