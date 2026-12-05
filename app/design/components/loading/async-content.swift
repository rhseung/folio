import FolioCore
import FolioDomain
import SwiftUI

// `LoadState` 하나를 그린다. 처음 읽는 중에는 받은 스켈레톤을, 처음 읽기가 실패하면 `LoadFailureCard`를, 값이 있으면 다시
// 읽는 중에도 그 값을 그린다. 다시 읽는 중이라는 표시(`LoadingMark`)는 화면이 머리글에 둔다.
struct AsyncContent<Value: Sendable, Content: View, Placeholder: View>: View {
    let state: LoadState<Value>
    let retry: () -> Void
    @ViewBuilder var content: (Value) -> Content
    @ViewBuilder var placeholder: Placeholder

    var body: some View {
        if let value = state.value {
            content(value)
        } else if state.phase == .failed {
            LoadFailureCard(detail: state.failure, retry: retry)
        } else {
            placeholder
        }
    }
}
