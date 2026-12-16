import Foundation
import XCTest
@testable import WEPlayback

final class WebWallpaperPropertyBridgePackageTests: XCTestCase {
    func testDeclaredPropertiesFromAWallpaperFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let json = #"{"type": "web", "file": "index.html", "general": {"properties": {"speed": {"type": "slider", "value": 4}, "on": {"type": "bool", "value": true}}}}"#
        try Data(json.utf8).write(to: folder.appending(path: "project.json"))

        let properties = WebWallpaperPropertyBridge.declaredProperties(wallpaperDirectory: folder)
        XCTAssertEqual(properties["speed"], .init(type: "slider", defaultValue: "4"))
        XCTAssertEqual(properties["on"]?.defaultValue, "true")
    }

    func testAFolderWithoutProjectFileHasNoProperties() {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        XCTAssertTrue(WebWallpaperPropertyBridge.declaredProperties(wallpaperDirectory: folder).isEmpty)
    }

    func testPagePathDropsTheLeadingSlashes() {
        XCTAssertEqual(WebWallpaperPropertyBridge.pagePath("//Users/me/a.png"), "Users/me/a.png")
        XCTAssertEqual(WebWallpaperPropertyBridge.pagePath("C:/a.png"), "C:/a.png")
    }

    func testAudioArrayIsTwoClampedBands() {
        let samples = WebWallpaperPropertyBridge.audioArray(left: [2, -1, .nan, 0.5], right: [0.25])
        XCTAssertEqual(samples.count, 128)
        XCTAssertEqual(Array(samples[0..<4]), [1, 0, 0, 0.5])
        XCTAssertEqual(samples[64], 0.25)
    }
}
