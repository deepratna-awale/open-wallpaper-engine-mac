import XCTest
@testable import OpenWallpaperEngine

/// `JSONSerialization.data(withJSONObject:)` raises an Objective-C exception that `try` can't
/// catch (NaN, infinity, a non-JSON type), which stops the app. Shipping code writes through
/// WEFormat's `CheckedJSONSerialization`, which throws instead.
final class JSONWriteLintTests: XCTestCase {
    static let scannedRoots = ["OpenWallpaperEngine", "OpenWallpaperEngineApp", "OpenWallpaperEngineSaver",
                               "OWEChromiumHelper", "EditorHelper", "MCPServer", "Packages"]

    func testShippingCodeWritesJSONThroughTheCheckedWriter() throws {
        let repository = AppIdentityLintTests.repository
        let raw = try NSRegularExpression(pattern: #"(?<![A-Za-z])JSONSerialization\s*\.\s*data\s*\(\s*withJSONObject"#)
        var offenders: [String] = []
        for root in Self.scannedRoots {
            let url = repository.appending(path: root)
            guard let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in files where file.pathExtension == "swift" {
                let path = file.path(percentEncoded: false)
                if path.contains("/Tests/") || path.contains("/.build/") || file.lastPathComponent == "CheckedJSONSerialization.swift" {
                    continue
                }
                let text = try String(contentsOf: file, encoding: .utf8)
                if raw.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil {
                    offenders.append(path.replacingOccurrences(of: repository.path(percentEncoded: false), with: ""))
                }
            }
        }
        XCTAssertEqual(offenders, [], "use CheckedJSONSerialization.data(withJSONObject:options:)")
    }
}
