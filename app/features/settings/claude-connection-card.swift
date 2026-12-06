import FolioAI
import FolioDomain
import FolioStorage
import SwiftUI

struct ClaudeConnectionCard: View {
    @Bindable var model: SettingsModel
    @AppStorage(Workspace.subscriptionKey) private var subscription = true

    var body: some View {
        Card {
            #if os(macOS)
            FormRow(
                label: String(localized: .settingsConnectionMethod), detail: model.connectionDetail(subscription: subscription),
                device: true, warns: model.connectionWarns(subscription: subscription)
            ) {
                Select(
                    selection: $subscription,
                    options: [(true, String(localized: .settingsSubscription)), (false, String(localized: .settingsApiKey))])
            }
            .onChange(of: subscription) { model.workspace.claudeRevision += 1 }
            #endif
            if let hint = model.keyHint, !model.replacingKey {
                FormRow(label: String(localized: .settingsApiKey)) {
                    Text(hint).font(Theme.Typeface.mono).foregroundStyle(Theme.Palette.textSecondary)
                    Button(.settingsChange) { model.replacingKey = true }
                }
            } else {
                FormRow(
                    label: String(localized: .settingsApiKey),
                    detail: model.keyNote
                        ?? (model.keyMissing(subscription: subscription) ? String(localized: .settingsApiKeyMissing) : nil),
                    warns: true
                ) {
                    SecureField("sk-ant-…", text: $model.apiKey)  // strings: data, the key's form
                        .pill(width: Theme.Size.textField).onSubmit(model.saveKey)
                    Button(.commonSave, action: model.saveKey).disabled(model.apiKey.isEmpty)
                }
            }
            // 관리자 키는 선택이다. 있으면 사용량을 Anthropic이 집계한 금액으로 읽는다.
            if let hint = model.adminHint, !model.replacingAdminKey {
                FormRow(label: String(localized: .settingsAdminKey), detail: String(localized: .settingsAdminKeyDetail), last: true) {
                    Text(hint).font(Theme.Typeface.mono).foregroundStyle(Theme.Palette.textSecondary)
                    Button(.settingsChange) { model.replacingAdminKey = true }
                }
            } else {
                FormRow(
                    label: String(localized: .settingsAdminKey), detail: model.adminNote ?? String(localized: .settingsAdminKeyDetail),
                    warns: model.adminNote != nil, last: true
                ) {
                    SecureField("sk-ant-admin…", text: $model.adminKey)  // strings: data, the key's form
                        .pill(width: Theme.Size.textField).onSubmit(model.saveAdminKey)
                    Button(.commonSave, action: model.saveAdminKey).disabled(model.adminKey.isEmpty)
                    if model.adminHint != nil { Button(.commonRemove, action: model.removeAdminKey) }
                }
            }
        }
    }
}
