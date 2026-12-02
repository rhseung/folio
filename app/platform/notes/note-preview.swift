import FolioDomain
import FolioMarkdown
import SwiftUI
import WebKit

struct NotePreview {
    var text: String
    var baseURL: URL?
    var math: MathSyntax = .latex
    var openNote: (String) -> Void = { _ in }
    var anchor: AppLink.Anchor?
    var noteLink: AppLink?
    var edit: (@MainActor (_ from: Int, _ to: Int, _ old: String, _ new: String) -> Bool)?
    var link: PreviewLink?
    var toggleMode: (@MainActor () -> Void)?
    var embeds: NoteEmbedSource?
    var revision = 0
    var views: NoteViews?
    var figureOnly: (@MainActor () -> Void)?
    var makeCard: (@MainActor (Int) -> Void)?

    @MainActor final class Coordinator {
        let page = NotePreviewPage.take()
        #if os(iOS)
        let fold = ScrollFold()
        #endif
    }

    @MainActor func makeCoordinator() -> Coordinator { Coordinator() }

    // `enabled`가 false이면 앞 탭 뒤에 남겨 둔 탭이므로, 이 페이지가 ⌘E를 받으면 안 된다. 웹 뷰는 SwiftUI의 비활성 버튼이 거절하기 전에 키를 먼저 받는다.
    @MainActor func update(
        _ page: NotePreviewPage, accent: CourseAccent, callouts: CalloutTable = .standard, dark: Bool,
        openLink: OpenLinkAction = OpenLinkAction(), enabled: Bool = true, select: (@MainActor (String?) -> Void)? = nil,
        openClaude: (@MainActor () -> Void)? = nil
    ) {
        page.select = select
        page.openClaude = openClaude
        page.openNote = openNote
        page.openLink = openLink
        page.noteLink = noteLink
        page.edit = edit
        page.toggleMode = enabled ? toggleMode : nil
        page.embeds = embeds
        if link?.page !== page { link?.page = page }
        page.link = link
        page.views = views
        page.figureOnly = figureOnly
        page.makeCard = makeCard
        if views?.page !== page { views?.page = page }
        page.show(text, baseURL: baseURL, math: math, accent: accent, callouts: callouts, dark: dark, revision: revision)
        page.reveal(anchor)
    }
}

#if os(macOS)
extension NotePreview: NSViewRepresentable {
    func makeNSView(context: Context) -> PreviewWebView {
        update(
            context.coordinator.page, accent: context.environment.accent, callouts: context.environment.noteCallouts,
            dark: context.environment.colorScheme == .dark,
            openLink: context.environment.openLink, enabled: context.environment.isEnabled, select: context.environment.selectClaude)
        return context.coordinator.page.view
    }

    func updateNSView(_ view: PreviewWebView, context: Context) {
        update(
            context.coordinator.page, accent: context.environment.accent, callouts: context.environment.noteCallouts,
            dark: context.environment.colorScheme == .dark,
            openLink: context.environment.openLink, enabled: context.environment.isEnabled, select: context.environment.selectClaude)
    }

    static func dismantleNSView(_ view: PreviewWebView, coordinator: Coordinator) { coordinator.page.recycle() }
}
#else
extension NotePreview: UIViewRepresentable {
    func makeUIView(context: Context) -> PreviewWebView {
        update(
            context.coordinator.page, accent: context.environment.accent, callouts: context.environment.noteCallouts,
            dark: context.environment.colorScheme == .dark,
            openLink: context.environment.openLink, select: context.environment.selectClaude,
            openClaude: context.environment.openClaude)
        context.coordinator.page.view.scrollView.obscure(top: context.environment.obscuredTop)
        fold(context.coordinator.page.view.scrollView, context: context)
        return context.coordinator.page.view
    }

    func updateUIView(_ view: PreviewWebView, context: Context) {
        view.scrollView.obscure(top: context.environment.obscuredTop)
        fold(view.scrollView, context: context)
        update(
            context.coordinator.page, accent: context.environment.accent, callouts: context.environment.noteCallouts,
            dark: context.environment.colorScheme == .dark,
            openLink: context.environment.openLink, select: context.environment.selectClaude,
            openClaude: context.environment.openClaude)
    }

    // 막대를 접으면 상태 막대도 사라지므로 위아래의 흐림을 걷어 본문만 남긴다.
    @MainActor private func fold(_ scrollView: UIScrollView, context: Context) {
        let fold = context.coordinator.fold
        fold.report = context.environment.foldBars
        if fold.report == nil { fold.stop() } else { fold.watch(scrollView) }
        let folded = context.environment.barsFolded
        if scrollView.topEdgeEffect.isHidden != folded {
            scrollView.topEdgeEffect.isHidden = folded
            scrollView.bottomEdgeEffect.isHidden = folded
        }
    }

    static func dismantleUIView(_ view: PreviewWebView, coordinator: Coordinator) {
        coordinator.fold.stop()
        view.scrollView.topEdgeEffect.isHidden = false
        view.scrollView.bottomEdgeEffect.isHidden = false
        coordinator.page.recycle()
    }
}
#endif
#if os(iOS)
extension UIScrollView {
    func obscure(top: CGFloat) {
        guard contentInset.top != top || topEdgeEffect.style != .soft else { return }
        let atTop = contentOffset.y <= -adjustedContentInset.top + 1
        contentInsetAdjustmentBehavior = .never
        contentInset.top = top
        verticalScrollIndicatorInsets.top = top
        if atTop { contentOffset.y = -top }
        // 막대 밑을 지나는 내용은 시스템이 흐리게 덮는다. 기본값은 막대 높이만큼 불투명한 띠라 본문이 선에서 끊겨 보인다.
        topEdgeEffect.style = .soft
        bottomEdgeEffect.style = .soft
    }
}

extension NotePreviewPage: WKUIDelegate {
    func webView(_ webView: WKWebView, contextMenuConfigurationFor element: WKContextMenuElementInfo) async -> UIContextMenuConfiguration? {
        guard let url = element.linkURL, let link = AppLink(url: url) else { return nil }
        let placements = LinkMenu.placements(multipleWindows: UIApplication.shared.supportsMultipleScenes)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let open = placements.map { placement in
                UIAction(title: placement.title, image: UIImage(systemName: placement.symbol)) { _ in self?.open(link.string, in: placement)
                }
            }
            let copy = UIAction(title: String(localized: .linkCopy), image: UIImage(systemName: "link")) { _ in copyLink(link) }
            return UIMenu(children: [UIMenu(options: .displayInline, children: open), copy])
        }
    }
}
#endif
