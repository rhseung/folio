import FolioDomain
import SwiftUI

// 앱 밖의 Claude가 바꾼 것은 사용자가 화면에서 보지 못했으므로, 확인을 누를 때까지 오늘 화면에 남긴다.
struct HistoryTodayNotice: View {
    @State private var model: HistoryModel
    @Environment(\.phoneShell) private var phone
    @Environment(\.openLink) private var openLink

    init(workspace: Workspace) { _model = State(initialValue: HistoryModel(workspace: workspace)) }

    var body: some View {
        let rows = model.unseen
        if !rows.isEmpty {
            notice(rows)
                .task(id: model.revision) { model.check() }
                .confirming($model.pending)
        }
    }

    private func notice(_ rows: [HistoryModel.Row]) -> some View {
        let shown = model.shown(rows)
        return NoticeCard(title: model.noticeTitle(rows), systemImage: "sparkles", tone: .info) {
            HStack(spacing: Theme.Space.s) {
                if !phone { Button(.historyOpen) { openLink(.place(.history)) }.buttonStyle(.ghost) }
                Button(.historySeen) { model.markSeen() }.buttonStyle(.prominent)
            }
        } rows: {
            ForEach(shown) { row in HistoryRow(model: model, row: row, last: !phone && row.id == shown.last?.id, opens: false) }
            if phone {
                Button {
                    openLink(.place(.history))
                } label: {
                    CardRow(last: true) {
                        Text(.historyOpen)
                        Spacer(minLength: Theme.Space.s)
                        RowChevron()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.pointing(.plain))
            }
        }
    }
}
