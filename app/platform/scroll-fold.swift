#if os(iOS)
import UIKit

// UIKit 스크롤 뷰(노트 미리보기)의 스크롤 방향으로 iPhone 틀의 막대를 접고 편다. SwiftUI의 탭 막대 접기는 WKWebView 안의
// 스크롤을 보지 못하므로 직접 잰다.
@MainActor final class ScrollFold {
    var report: (@MainActor (Bool) -> Void)?
    private var observation: NSKeyValueObservation?
    private var last: CGFloat = 0
    private var travel: CGFloat = 0
    // 손가락 떨림이나 짧은 되감기로 막대가 깜빡이지 않게 한 방향으로 이만큼 움직여야 바꾼다.
    private let threshold = Theme.Space.xl

    func watch(_ scrollView: UIScrollView) {
        guard observation == nil else { return }
        last = scrollView.contentOffset.y
        observation = scrollView.observe(\.contentOffset) { [weak self] view, _ in
            MainActor.assumeIsolated { self?.moved(view) }
        }
    }

    func stop() {
        observation?.invalidate()
        observation = nil
        travel = 0
    }

    private func moved(_ view: UIScrollView) {
        let y = view.contentOffset.y
        let dy = y - last
        last = y
        let top = -view.adjustedContentInset.top
        let bottom = max(top, view.contentSize.height + view.adjustedContentInset.bottom - view.bounds.height)
        if y <= top + threshold {
            travel = 0
            report?(false)
            return
        }
        // 앵커로 옮기기와 다시 그리기 같은 코드의 스크롤, 끝에서 되튀는 움직임은 방향으로 치지 않는다.
        guard view.isTracking || view.isDecelerating, y < bottom else { return }
        if (dy > 0) != (travel > 0) { travel = 0 }
        travel += dy
        if travel > threshold {
            report?(true)
        } else if travel < -threshold {
            report?(false)
        }
    }
}
#endif
