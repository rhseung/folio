#if os(macOS)
import AppKit
import FolioMarkdown
import SwiftUI
import WebKit

@MainActor final class ReferenceCardPage: NSObject, WKNavigationDelegate {
    let host: ReferenceCardHost
    private let files = LocalFileScheme()
    private var loading: WKNavigation?
    private var loaded: ((CGFloat) -> Void)?
    private var tallest = CGFloat.greatestFiniteMagnitude

    var web: WKWebView { host.web }
    var shown: Bool { !host.isHidden }

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.userContentController.addUserScript(
            WKUserScript(
                source: NoteStyle.reader, injectionTime: .atDocumentEnd,
                forMainFrameOnly: true, in: .defaultClient))
        config.setURLSchemeHandler(files, forURLScheme: LocalFileScheme.scheme)
        host = ReferenceCardHost(web: WKWebView(frame: .zero, configuration: config))
        super.init()
        web.navigationDelegate = self
        host.isHidden = true
    }

    func load(
        _ card: HTMLRenderer.ReferenceCard, math: String, accent: CourseAccent, callouts: CalloutTable, baseURL: URL?, width: CGFloat,
        maxHeight: CGFloat,
        done: @escaping (CGFloat) -> Void
    ) {
        hide()
        loaded = done
        tallest = maxHeight
        // 불러오는 동안 높이를 아주 낮게 두어, 페이지 높이가 뷰가 아니라 내용의 높이가 되게 한다.
        host.resize(CGSize(width: width, height: Theme.Space.xxs))
        files.root = LocalFileScheme.root(for: baseURL)
        let page =
            "<!doctype html><html><head><meta charset=utf-8>\(NoteStyle.viewport)<style>\(NoteStyle.variables(accent: accent))\(NoteStyle.css)\(NoteStyle.callouts(callouts))\(Self.css)</style></head>"
            + "<body class=\"note\" data-math=\"\(card.math ?? math)\">\(card.html)</body></html>"
        loading = web.loadHTMLString(page, baseURL: LocalFileScheme.base(for: baseURL))
    }

    func hide() {
        loading = nil
        loaded = nil
        host.isHidden = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard navigation === loading, let done = loaded else { return }
        loading = nil
        loaded = nil
        let tallest = tallest
        Task {
            let measure =
                "const h = Math.ceil(document.body.getBoundingClientRect().height); "
                + "document.documentElement.classList.toggle('cut', h > tallest); return h"
            let height = try? await web.callAsyncJavaScript(measure, arguments: ["tallest": Double(tallest)], contentWorld: .defaultClient)
            guard let height = (height as? NSNumber)?.doubleValue, height > 0 else { return }
            done(CGFloat(height))
        }
    }

    private static let css =
        "html{overflow:hidden}body.note{margin:0;padding:\(Int(Theme.Space.m))px \(Int(Theme.Space.l))px;max-width:none}"
        + "body.note>:first-child{margin-top:0}body.note>:last-child{margin-bottom:0}"
        + "html.cut{-webkit-mask-image:linear-gradient(to bottom,#000 calc(100% - \(Int(Theme.Space.xl))px),transparent)}"
}
#endif
