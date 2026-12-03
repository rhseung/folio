#if os(iOS)
import SwiftUI
import UIKit

// iOS 26의 탭 막대는 `toolbarVisibility`로도 `setTabBarHidden(_:animated:)`로도 제자리에서 흐려지기만 한다. 아래로 밀려
// 내려가게 하려고 탭 막대 뷰를 직접 옮긴다. 안전 영역은 그대로 두므로 막대 밑을 지나는 본문도 움직이지 않는다.
struct TabBarFold: UIViewRepresentable {
    let folded: Bool
    // 스크롤로 막대를 접는 화면이다. 시스템의 탭 막대 줄이기도 같은 스크롤을 보므로, 끄지 않으면 감춘 탭 막대가 줄어든 채로
    // 돌아온다.
    let folds: Bool
    // 탭마다 페이지가 있고 모두 같은 탭 막대를 찾으므로, 뒤에 있는 탭의 페이지가 앞 탭이 접은 막대를 되돌리지 않게 한다.
    let front: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let folded = folded
        let folds = folds
        guard front else { return }
        // 처음 그릴 때는 아직 창에 붙지 않아 탭 막대 컨트롤러를 찾지 못하므로 다음 차례에 찾는다.
        Task { @MainActor in
            guard let tabs = view.tabs else { return }
            tabs.tabBarMinimizeBehavior = folds ? .never : .onScrollDown
            let bar = tabs.tabBar
            // `frame`은 `transform`이 들어간 값이라 접힌 뒤에는 거리가 0으로 나온다. `center`와 `bounds`는 옮기기 전 자리다.
            let drop = folded ? tabs.view.bounds.height - (bar.center.y - bar.bounds.height / 2) : 0
            guard bar.transform.ty != drop else { return }
            bar.isUserInteractionEnabled = !folded
            UIView.animate(Theme.Motion.standard) { bar.transform = CGAffineTransform(translationX: 0, y: drop) }
        }
    }
}

extension UIView {
    fileprivate var tabs: UITabBarController? {
        var next: UIResponder? = self
        while let responder = next {
            if let tabs = responder as? UITabBarController { return tabs }
            next = responder.next
        }
        return nil
    }
}
#endif
