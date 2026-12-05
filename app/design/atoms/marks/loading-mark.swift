import FolioDomain
import SwiftUI

// 값을 보이는 채로 다시 읽는 중이라는 표시다. 내용을 가리거나 흐리지 않고 머리글 옆에 작게 둔다. 다시 읽기는 대개 짧아서
// `loadingDelay`가 지나야 나타난다.
struct LoadingMark: View {
    @State private var shown = false

    var body: some View {
        ProgressView().controlSize(.small)
            .opacity(shown ? 1 : 0)
            .accessibilityLabel(Text(.commonLoading))
            .task {
                guard (try? await Task.sleep(for: Theme.Motion.loadingDelay)) != nil else { return }
                withAnimation(Theme.Motion.quick) { shown = true }
            }
    }
}
