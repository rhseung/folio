import SwiftUI

struct GlassSearchField: View {
    let prompt: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.Palette.textTertiary).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain).focused(focus).submitLabel(.search).autocorrectionDisabled()
        }
        .padding(.horizontal, Theme.Space.l)
        .frame(height: Theme.Size.touchTarget)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
