#if os(iOS)
import FolioActions
import FolioDomain
import SwiftUI

// 아직 만들지 않은 수업을 누르면 여는 시트다. 길게 누르는 메뉴와 같은 일을 한다.
struct SuggestedSessionSheet: View {
    @Environment(Workspace.self) private var workspace
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let title: String
    let item: Workspace.SuggestedSession
    let openNote: (UUID) -> Void
    let edit: (SessionSheetRequest) -> Void

    private var model: SessionMenuModel { SessionMenuModel(workspace: workspace, courseId: item.courseId) }

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            SheetHeader(title: title) {
                Button(.commonClose, systemImage: "xmark") { dismiss() }.buttonStyle(.glassCircle)
            } trailing: {
                EmptyView()
            }
            Card {
                if let link = model.link(of: item) {
                    row(.sessionsJoinOnline, "video") { JoinOnlineButton.join(link, openURL) }
                }
                if model.isToday(item) {
                    row(.sessionsOpenRoughNote, "doc.text") { if let id = model.roughNote(item) { openNote(id) } }
                }
                row(.sessionsRecord, "mic") { model.record(item) }.disabled(model.isRecording)
                row(.sessionsMakeSessionOnly, "calendar", last: true) { model.make(item) }
            }
            Card {
                row(.sessionsMarkAbsent, "xmark") { model.make(item, attendance: .absent) }.disabled(!model.canMark(item, .absent))
                row(.sessionsMarkExcused, "flag") { model.make(item, attendance: .excused) }.disabled(!model.canMark(item, .excused))
                row(.sessionsCancelled, "pause") { model.make(item, kind: .cancelled) }
                row(.commonEditEllipsis, "pencil", last: true) {
                    edit(SessionSheetRequest(course: item.courseId, start: item.suggestion.date))
                }
            }
        }
        .padding(Theme.Space.l)
        .fittedSheet()
    }

    private func row(
        _ title: LocalizedStringResource, _ symbol: String, last: Bool = false, action: @escaping () -> Void
    ) -> some View {
        ActionRow(title: String(localized: title), symbol: symbol, last: last) {
            dismiss()
            action()
        }
    }
}
#endif
