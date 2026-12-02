import FolioDomain
import FolioMarkdown
import SwiftUI
import WebKit

struct HTMLView {
    let body: String
    var baseURL: URL?
    var mathSyntax = "latex"
    var openNote: (String) -> Void = { _ in }
    var onAction: (URL) -> Void = { _ in }

    func head(accent: CourseAccent, callouts: CalloutTable) -> String {
        "<!doctype html><html><head><meta charset=utf-8>\(NoteStyle.viewport)<style>"
            + "\(NoteStyle.variables(accent: accent))\(NoteStyle.css)\(NoteStyle.callouts(callouts))</style></head>"
            + "<body class=\"note\" data-math=\"\(mathSyntax)\">"
    }

    func page(accent: CourseAccent, callouts: CalloutTable) -> String {
        head(accent: accent, callouts: callouts) + "\(body)</body></html>"
    }

    @MainActor func makeWebView(_ coordinator: Coordinator) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.userContentController.addUserScript(
            WKUserScript(
                source: NoteStyle.reader, injectionTime: .atDocumentEnd,
                forMainFrameOnly: true, in: .defaultClient))
        config.setURLSchemeHandler(coordinator.files, forURLScheme: LocalFileScheme.scheme)
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = coordinator
        #if os(macOS)
        view.setValue(false, forKey: "drawsBackground")
        #else
        view.isOpaque = false
        view.backgroundColor = .clear
        #endif
        return view
    }

    @MainActor func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor func update(
        _ view: WKWebView, _ coordinator: Coordinator, accent: CourseAccent, callouts: CalloutTable, openLink: OpenLinkAction
    ) {
        coordinator.openNote = openNote
        coordinator.onAction = onAction
        coordinator.openLink = openLink
        let page = page(accent: accent, callouts: callouts)
        guard coordinator.loaded != page else { return }
        // 다시 불러오면 키를 누를 때마다 페이지가 비고 스크롤 위치를 잃는다.
        if coordinator.ready, let loaded = coordinator.loaded, loaded.hasPrefix(head(accent: accent, callouts: callouts)) {
            coordinator.loaded = page
            view.callAsyncJavaScript("window.folioReader?.update(html)", arguments: ["html": body], in: nil, in: .defaultClient)
            return
        }
        coordinator.loaded = page
        coordinator.ready = false
        coordinator.files.root = LocalFileScheme.root(for: baseURL)
        view.loadHTMLString(page, baseURL: LocalFileScheme.base(for: baseURL))
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        var openNote: (String) -> Void = { _ in }
        var onAction: (URL) -> Void = { _ in }
        var openLink = OpenLinkAction()
        var loaded: String?
        var ready = false
        let files = LocalFileScheme()

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { ready = true }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard action.navigationType == .linkActivated, let url = action.request.url else { return .allow }
            open(url, modifiers: KeyCombo.Modifiers(action.modifierFlags))
            return .cancel
        }

        func open(_ url: URL, modifiers: KeyCombo.Modifiers = []) {
            if AppLink.isAction(url) { return onAction(url) }
            LinkClicks.with(modifiers) { NoteLinks.open(url.absoluteString, base: nil, openNote: openNote, openLink: openLink) }
        }
    }
}

#if os(macOS)
extension HTMLView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { makeWebView(context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) {
        update(
            view, context.coordinator, accent: context.environment.accent, callouts: context.environment.noteCallouts,
            openLink: context.environment.openLink)
    }
}
#else
extension HTMLView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { makeWebView(context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) {
        update(
            view, context.coordinator, accent: context.environment.accent, callouts: context.environment.noteCallouts,
            openLink: context.environment.openLink)
    }
}
#endif
