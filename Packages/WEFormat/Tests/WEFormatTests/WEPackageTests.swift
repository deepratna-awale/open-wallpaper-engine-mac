import XCTest
@testable import WEFormat

/// The package writer's bytes: WE's layout, entries sorted by path, read back as written.
final class WEPackageTests: XCTestCase {
    func testWritesWEsLayoutAndReadsItBack() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "WEPackageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let scene = folder.appending(path: "scene.json"), texture = folder.appending(path: "bg.tex")
        try Data("{}".utf8).write(to: scene)
        try Data("TEXV0005".utf8).write(to: texture)
        let package = folder.appending(path: "scene.pkg")
        try WEPackage.write(["scene.json": scene, "materials/bg.tex": texture], to: package)

        let data = try Data(contentsOf: package)
        var expected = Data()
        func u32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { expected.append(contentsOf: $0) } }
        func string(_ value: String) { u32(UInt32(value.utf8.count)); expected.append(contentsOf: Array(value.utf8)) }
        string(WEPackage.sceneMagic)
        u32(2)
        string("materials/bg.tex"); u32(0); u32(8)
        string("scene.json"); u32(8); u32(2)
        expected.append(contentsOf: Array("TEXV0005{}".utf8))
        XCTAssertEqual(data, expected)

        let read = try WEPackage.read(data)
        XCTAssertEqual(read.magic, WEPackage.sceneMagic)
        XCTAssertEqual(read.files, ["materials/bg.tex": Data("TEXV0005".utf8), "scene.json": Data("{}".utf8)])
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.hasPrefix(".partial-") })
    }
}
