import FolioDomain
import SwiftUI

// 처음 읽기가 실패한 묶음의 자리다. 빈 목록으로 그리면 자료가 없는 것으로 읽히므로, 읽지 못했다는 것과 다시 읽는 단추를 보인다.
struct LoadFailureCard: View {
    var detail: String?
    let retry: () -> Void

    var body: some View {
        NoticeCard(title: String(localized: .commonLoadFailed), detail: detail, systemImage: "exclamationmark.triangle.fill") {
            Button(.commonRetry, action: retry).buttonStyle(.ghost)
        }
    }
}
