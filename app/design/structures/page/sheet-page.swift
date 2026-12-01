import SwiftUI

// iPhone에서 읽기만 하는 내용을 시트로 여는 틀이다.
struct SheetPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                SheetHeader(title: title) {
                    Button(.commonClose, systemImage: "xmark") { dismiss() }.buttonStyle(.glassCircle)
                } trailing: {
                    EmptyView()
                }
                content
            }
            .padding(Theme.Space.l)
        }
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.text)
        .environment(\.phoneShell, true)
        .presentationBackground(Theme.Palette.page)
        .presentationDragIndicator(.visible)
    }
}
