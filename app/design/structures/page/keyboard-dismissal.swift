import SwiftUI

extension EnvironmentValues {
    // 키보드 위에 자기 칸을 띄우는 화면은 끈다. 두 띠가 겹친다.
    @Entry var keyboardBar = true
}

// 키보드에 닫는 키가 없는 칸(여러 줄, 숫자)이 많아서 키보드 위에 내리기를 두고, 끌어서도 내린다. 시스템의 키보드 띠는 여백을
// 정할 수 없어 단추의 아래가 키보드의 둥근 모서리에 걸리므로 쓰지 않는다.
struct KeyboardDismissal: ViewModifier {
    @Environment(\.phoneShell) private var phone
    @Environment(\.keyboardBar) private var bar
    @State private var shown = false

    func body(content: Content) -> some View {
        #if os(iOS)
        if phone {
            content
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if shown, bar {
                        Button(.commonHideKeyboard, systemImage: "keyboard.chevron.compact.down") {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                        .buttonStyle(.glassCircle)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.horizontal, Theme.Space.l)
                        .padding(.vertical, Theme.Space.s)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in shown = true }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in shown = false }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    func keyboardDismissal() -> some View { modifier(KeyboardDismissal()) }
}
