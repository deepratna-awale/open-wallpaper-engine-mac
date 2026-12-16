import SwiftUI
import WebKit
import WEPlayback

/// A web wallpaper's page, given Wallpaper Engine's web API the way the Mac app gives it: the
/// property listener with the project's values and the pause calls (`WebWallpaperPropertyBridge`).
struct WebWallpaperView: UIViewRepresentable {
    let page: URL
    let folder: URL
    let isActive: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(folder: folder)
    }

    func makeUIView(context: Context) -> WKWebView {
        context.coordinator.makeWebView(loading: page)
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.setPaused(!isActive)
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.tearDown(webView)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let folder: URL
        private var isPaused = false
        private weak var webView: WKWebView?

        init(folder: URL) {
            self.folder = folder
        }

        func makeWebView(loading page: URL) -> WKWebView {
            let configuration = WKWebViewConfiguration()
            configuration.allowsInlineMediaPlayback = true
            configuration.mediaTypesRequiringUserActionForPlayback = []
            let content = configuration.userContentController
            content.addUserScript(WKUserScript(source: WebWallpaperPropertyBridge.pauseScript,
                                               injectionTime: .atDocumentStart, forMainFrameOnly: true))
            content.addUserScript(WKUserScript(source: WebWallpaperPropertyBridge.bootstrapScript,
                                               injectionTime: .atDocumentStart, forMainFrameOnly: true))
            let ignored = IgnoredMessages()
            content.add(ignored, name: WebWallpaperPropertyBridge.audioMessageName)
            content.add(ignored, name: WebWallpaperPropertyBridge.frameMessageName)

            let webView = WKWebView(frame: .zero, configuration: configuration)
            webView.navigationDelegate = self
            webView.isOpaque = false
            webView.backgroundColor = .black
            webView.scrollView.isScrollEnabled = false
            webView.scrollView.contentInsetAdjustmentBehavior = .never
            webView.loadFileURL(page, allowingReadAccessTo: folder)
            self.webView = webView
            return webView
        }

        func setPaused(_ paused: Bool) {
            guard paused != isPaused else { return }
            isPaused = paused
            // WE's order: the page hears setPaused, then its callbacks and media are held.
            webView?.evaluateJavaScript(WebWallpaperPropertyBridge.setPausedScript(paused) +
                                        WebWallpaperPropertyBridge.wpxPauseScript(paused), completionHandler: nil)
        }

        func tearDown(_ webView: WKWebView) {
            webView.stopLoading()
            webView.navigationDelegate = nil
            webView.configuration.userContentController.removeAllScriptMessageHandlers()
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            decisionHandler(isMainFrame && !allowsMainFrame(navigationAction.request.url) ? .cancel : .allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let properties = WebWallpaperPropertyBridge.declaredProperties(wallpaperDirectory: folder)
            let values = WebWallpaperPropertyBridge.currentValues(properties: properties, stored: [:])
            var script = ""
            if let user = WebWallpaperPropertyBridge.applyUserPropertiesScript(
                WebWallpaperPropertyBridge.payload(properties: properties, values: values), full: true) {
                script += user
            }
            script += WebWallpaperPropertyBridge.applyGeneralPropertiesScript(fps: Int(webView.window?.windowScene?.screen.maximumFramesPerSecond ?? 60))
            if isPaused {
                script += WebWallpaperPropertyBridge.setPausedScript(true) + WebWallpaperPropertyBridge.wpxPauseScript(true)
            }
            webView.evaluateJavaScript(script, completionHandler: nil)
        }

        /// Wallpaper Engine keeps a wallpaper self-contained: the page may load its own files
        /// and `about:blank`, and its links never take it elsewhere.
        private func allowsMainFrame(_ url: URL?) -> Bool {
            guard let url else { return false }
            if url.absoluteString.lowercased() == "about:blank" { return true }
            guard url.isFileURL else { return false }
            let root = folder.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
            let path = url.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
            return path.hasPrefix(root.hasSuffix("/") ? root : root + "/")
        }
    }

    /// Takes the bridge's audio and heartbeat messages, which nothing on iPad listens to yet.
    private final class IgnoredMessages: NSObject, WKScriptMessageHandler {
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {}
    }
}
