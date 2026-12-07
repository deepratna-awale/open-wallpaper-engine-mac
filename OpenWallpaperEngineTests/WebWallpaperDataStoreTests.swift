import WebKit
import XCTest
@testable import OpenWallpaperEngine

@MainActor
final class WebWallpaperDataStoreTests: XCTestCase {
    func testAFolderAlwaysFindsTheSameStore() {
        let folder = URL(fileURLWithPath: "/Library/Wallpapers/123456")
        XCTAssertEqual(WebWallpaperDataStore.identifier(for: folder), WebWallpaperDataStore.identifier(for: folder))
        XCTAssertEqual(WebWallpaperDataStore.identifier(for: folder),
                       WebWallpaperDataStore.identifier(for: URL(fileURLWithPath: "/Library/Wallpapers/./123456/")))
    }

    func testWallpapersDontShareAStore() {
        let first = WebWallpaperDataStore.identifier(for: URL(fileURLWithPath: "/Library/Wallpapers/123456"))
        let second = WebWallpaperDataStore.identifier(for: URL(fileURLWithPath: "/Library/Wallpapers/654321"))
        XCTAssertNotEqual(first, second)
    }

    func testTheWebKitStoreIsTheWallpapersOwn() {
        let folder = FileManager.default.temporaryDirectory.appending(path: "WebWallpaperDataStoreTests-\(UUID().uuidString)")
        let store = WebWallpaperDataStore.store(for: folder)
        XCTAssertTrue(store.isPersistent)
        XCTAssertEqual(store.identifier, WebWallpaperDataStore.identifier(for: folder))
        XCTAssertFalse(store === WKWebsiteDataStore.default())
    }

    /// Two wallpapers on the one local origin each see only what they stored themselves.
    func testLocalStorageStaysWithItsWallpaper() async throws {
        let first = FileManager.default.temporaryDirectory.appending(path: "WebWallpaperDataStoreTests-\(UUID().uuidString)")
        let second = FileManager.default.temporaryDirectory.appending(path: "WebWallpaperDataStoreTests-\(UUID().uuidString)")
        defer {
            for folder in [first, second] {
                let identifier = WebWallpaperDataStore.identifier(for: folder)
                Task { try? await WKWebsiteDataStore.remove(forIdentifier: identifier) }
            }
        }
        let writer = try await page(for: first)
        _ = try await writer.evaluateJavaScript("localStorage.setItem('owe', 'first'); localStorage.getItem('owe')")
        let reader = try await page(for: second)
        let seen = try await reader.evaluateJavaScript("localStorage.getItem('owe')")
        XCTAssertTrue(seen == nil || seen is NSNull, "\(String(describing: seen))")
        let again = try await page(for: first)
        let own = try await again.evaluateJavaScript("localStorage.getItem('owe')") as? String
        XCTAssertEqual(own, "first")
    }

    private func page(for folder: URL) async throws -> WKWebView {
        let configuration = WebWallpaperView.makeConfiguration()
        configuration.websiteDataStore = WebWallpaperDataStore.store(for: folder)
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 10, height: 10), configuration: configuration)
        let loaded = expectation(description: "loaded")
        let delegate = LoadDelegate { loaded.fulfill() }
        webView.navigationDelegate = delegate
        webView.loadHTMLString("<html></html>", baseURL: WebNavigationPolicy.embedPageURL)
        await fulfillment(of: [loaded], timeout: 10)
        withExtendedLifetime(delegate) {}
        return webView
    }

    private final class LoadDelegate: NSObject, WKNavigationDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { done() }
    }
}
