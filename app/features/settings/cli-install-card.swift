#if os(macOS)
import SwiftUI

// 설정의 정보 묶음과 첫 실행 설정의 CLI 단계가 함께 쓴다.
struct CLIInstallCard: View {
    let model: SettingsModel
    @State private var copied = false

    var body: some View {
        Card {
            FormRow(label: String(localized: .settingsCliState), last: model.cli.command == nil) {
                HStack(spacing: Theme.Space.m) {
                    Text(model.cliStatus).foregroundStyle(Theme.Palette.textSecondary)
                    if model.offersCLIInstall {
                        Button(.settingsCliInstall) {
                            model.copyCLICommandAndOpenTerminal()
                            copied = true
                        }.buttonStyle(.pointing(.bordered))
                    }
                }
            }
            if let command = model.cli.command {
                CardRow(last: true) {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                            Text(command).font(Theme.Typeface.mono).foregroundStyle(Theme.Palette.textSecondary)
                                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: Theme.Space.s)
                            Button(copied ? .settingsCliCopied : .settingsCliCopy) {
                                model.copyCLICommand()
                                copied = true
                            }
                        }
                        Text(.settingsCliNote).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
        .onAppear { model.refreshCLI() }
        // 사용자는 명령을 터미널에서 돌리고 돌아온다.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refreshCLI() }
    }
}
#endif
