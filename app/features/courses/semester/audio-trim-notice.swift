import FolioDomain
import SwiftUI

struct AudioTrimNotice: View {
    let model: SemesterModel
    let audio: SemesterModel.AudioNotice
    @State private var confirming = false

    var body: some View {
        NoticeCard(
            title: String(localized: .semesterAudioTitle(audio.count, audio.bytes.formatted(.byteCount(style: .file)))),
            detail: audio.kept > 0 ? String(localized: .semesterAudioDetailKept(audio.kept)) : String(localized: .semesterAudioDetail),
            systemImage: "waveform.badge.minus"
        ) {
            Button(.semesterAudioTrimEllipsis) { confirming = true }.buttonStyle(.secondary)
        } rows: {
            ForEach(Array(audio.items.enumerated()), id: \.element.id) { i, item in
                CardRow(last: i == audio.items.count - 1) {
                    Text(item.course.title).lineLimit(1)
                    Spacer()
                    Text(.semesterAudioRow(item.count, item.bytes.formatted(.byteCount(style: .file))))
                        .font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).monospacedDigit()
                }
            }
        }
        .confirmationDialog(model.trimConfirmation(), isPresented: $confirming) {
            Button(.semesterAudioTrim, role: .destructive) { Task { await model.trim() } }
        } message: {
            Text(.semesterAudioConfirmMessage)
        }
    }
}
