import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import WEFormat
import XCTest
@testable import OWESceneEditing

/// Save as New Wallpaper: a new folder with the edits baked in, packed as WE publishes a scene;
/// the source untouched.
final class LocalWallpaperWriterTests: XCTestCase {
    private var root: URL!
    private var source: URL!
    private var library: URL!

    override func setUpWithError() throws {
        root = try Fixtures.temporaryDirectory()
        source = root.appending(path: "123456", directoryHint: .isDirectory)
        library = root.appending(path: "Library", directoryHint: .isDirectory)
        let fm = FileManager.default
        try fm.createDirectory(at: source.appending(path: "materials"), withIntermediateDirectories: true)
        try Data(#"{"title": "Rainy City", "type": "scene", "file": "scene.json", "workshopid": "123456", "workshopurl": "steam://x", "preview": "preview.jpg"}"#.utf8)
            .write(to: source.appending(path: "project.json"))
        try Fixtures.sceneData.write(to: source.appending(path: "scene.json"))
        try Data("jpg".utf8).write(to: source.appending(path: "preview.jpg"))
        try Data("tex".utf8).write(to: source.appending(path: "materials/rain.tex"))
        try fm.createDirectory(at: source.appending(path: ".owe-source"), withIntermediateDirectories: true)
        try Data("cache".utf8).write(to: source.appending(path: ".owe-source/scene.pkg"))
        try fm.createSymbolicLink(at: source.appending(path: "dependency"), withDestinationURL: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func snapshot(_ folder: URL) throws -> [String: Data] {
        var files: [String: Data] = [:]
        // The temporary folder is behind a link (/var → /private/var); paths are compared resolved.
        let base = folder.resolvingSymlinksInPath().path
        let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])!
        for case let url as URL in enumerator where (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true {
            files[String(url.resolvingSymlinksInPath().path.dropFirst(base.count + 1))] = try Data(contentsOf: url)
        }
        return files
    }

    /// The files of the copy's `scene.pkg`.
    private func package(_ folder: URL) throws -> [String: Data] {
        let read = try WEPackage.read(Data(contentsOf: folder.appending(path: "scene.pkg")))
        XCTAssertEqual(read.magic, WEPackage.sceneMagic)
        return read.files
    }

    func testALinkedWallpaperFolderIsCopied() throws {
        let linked = root.appending(path: "linked", directoryHint: .notDirectory)
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: source)
        let folder = try LocalWallpaperWriter().save(.init(directory: linked, sceneFile: "scene.json"), scene: Fixtures.sceneData,
                                                     title: "Linked", into: library)
        XCTAssertEqual(Set(try snapshot(folder).keys), ["project.json", "preview.jpg", "scene.pkg"])
        XCTAssertEqual(Set(try package(folder).keys), ["scene.json", "materials/rain.tex"])
    }

    func testAThumbnailReplacesTheSourcesPreviewInTheCopyOnly() throws {
        let before = try snapshot(source)
        let gif = WallpaperThumbnail(kind: .gif, data: Data("GIF89a-new".utf8), side: 256)
        let folder = try LocalWallpaperWriter().save(.init(directory: source, sceneFile: "scene.json"), scene: Fixtures.sceneData,
                                                     title: "Animated", into: library, thumbnail: gif)
        XCTAssertEqual(try snapshot(source), before, "the installed wallpaper keeps its preview")
        let written = try snapshot(folder)
        XCTAssertEqual(written["preview.gif"], gif.data)
        XCTAssertNil(written["preview.jpg"], "the source's preview.jpg, which project.json named, goes")
        let project = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(written["project.json"])) as? [String: Any])
        XCTAssertEqual(project["preview"] as? String, "preview.gif")
    }

    func testWritingAThumbnailInPlaceNamesItAndKeepsOtherFiles() throws {
        let still = WallpaperThumbnail(kind: .image, data: Data("jpg-new".utf8), side: 1024)
        try LocalWallpaperWriter().writeThumbnail(still, into: source)
        let written = try snapshot(source)
        XCTAssertEqual(written["preview.jpg"], still.data, "the same name is written over")
        XCTAssertEqual(written["materials/rain.tex"], Data("tex".utf8))
        let project = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(written["project.json"])) as? [String: Any])
        XCTAssertEqual(project["preview"] as? String, "preview.jpg")
        XCTAssertEqual(project["workshopid"] as? String, "123456", "nothing else in project.json changes")
    }

    func testWritesANewLocalWallpaperWithTheEdits() throws {
        let before = try snapshot(source)
        var overlay = SceneEditOverlay()
        overlay.setField("alpha", to: .number(0.25), of: 10)
        let scene = try overlay.applied(to: Fixtures.sceneData)
        let folder = try LocalWallpaperWriter().save(.init(directory: source, sceneFile: "scene.json"), scene: scene,
                                                     title: "Rainy City (Edited)", into: library)

        XCTAssertEqual(folder.lastPathComponent, "Rainy City (Edited)")
        XCTAssertEqual(try snapshot(source), before, "the installed wallpaper is never modified")
        let written = try snapshot(folder)
        XCTAssertEqual(Set(written.keys), ["project.json", "preview.jpg", "scene.pkg"],
                       "project.json and the preview beside the package, as WE publishes a scene")
        let packed = try package(folder)
        XCTAssertEqual(Set(packed.keys), ["scene.json", "materials/rain.tex"], "hidden folders and symbolic links stay behind")
        XCTAssertEqual((try Fixtures.object(10, in: packed["scene.json"]!)["alpha"] as? NSNumber)?.doubleValue, 0.25)
        let project = try JSONSerialization.jsonObject(with: written["project.json"]!) as! [String: Any]
        XCTAssertEqual(project["title"] as? String, "Rainy City (Edited)")
        XCTAssertNil(project["workshopid"], "the copy is a local wallpaper with its own identity")
        XCTAssertNil(project["workshopurl"])
        XCTAssertEqual(project["file"] as? String, "scene.json")
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: library.path).contains { $0.hasPrefix(".owe-editor-") },
                       "no staging folder is left")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(),
                       ["preview.jpg", "project.json", "scene.pkg"], "no scratch files are left")
    }

    func testAPackedScenesFilesGoIntoTheCopysPackage() throws {
        try Data("pkg".utf8).write(to: source.appending(path: "scene.pkg"))
        let files = ["scene.json": Fixtures.sceneData, "materials/rain.tex": Data("packed".utf8),
                     "models/bg.json": Data("{}".utf8)]
        let folder = try LocalWallpaperWriter().save(.init(directory: source, sceneFile: "scene.json", packageFiles: files,
                                                           packageName: "scene.pkg"),
                                                     scene: Data("{\"objects\":[]}".utf8), title: "Packed", into: library)
        let packed = try package(folder)
        XCTAssertEqual(packed["materials/rain.tex"], Data("packed".utf8), "the package's files win, as the loader reads them")
        XCTAssertEqual(packed["models/bg.json"], Data("{}".utf8))
        XCTAssertEqual(packed["scene.json"], Data("{\"objects\":[]}".utf8), "the edited scene, not the source package's")
    }

    /// WE reads textures only from `.tex` files: the editor's PNG and JPEG textures are written as
    /// one; other files go in as they are.
    func testPictureTexturesArePackedAsTex() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 4, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let png = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let assets = root.appending(path: "assets")
        try FileManager.default.createDirectory(at: assets.appending(path: "materials/editor"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: assets.appending(path: "sounds"), withIntermediateDirectories: true)
        try (png as Data).write(to: assets.appending(path: "materials/editor/logo-1.png"))
        try (png as Data).write(to: assets.appending(path: "sounds/cover.png"))
        let encoder = TextureImportTests.RecordingEncoder()
        let folder = try LocalWallpaperWriter().save(.init(directory: source, sceneFile: "scene.json", assetsDirectory: assets),
                                                     scene: Fixtures.sceneData, title: "Logo", into: library, encoder: encoder)
        let packed = try package(folder)
        XCTAssertEqual(packed["materials/editor/logo-1.tex"], Data("tex 4x2 rgba8888".utf8))
        XCTAssertNil(packed["materials/editor/logo-1.png"])
        XCTAssertEqual(packed["sounds/cover.png"], png as Data, "not a texture")
        XCTAssertEqual(encoder.textures.map { $0.options }, [TextureImportOptions()], "WE's default import options")
    }

    func testFolderNamesAreUniqueAndSafe() throws {
        let writer = LocalWallpaperWriter()
        let first = try writer.save(.init(directory: source, sceneFile: "scene.json"), scene: Fixtures.sceneData,
                                    title: "A/B: C", into: library)
        let second = try writer.save(.init(directory: source, sceneFile: "scene.json"), scene: Fixtures.sceneData,
                                     title: "A/B: C", into: library)
        XCTAssertEqual(first.lastPathComponent, "A-B- C")
        XCTAssertEqual(second.lastPathComponent, "A-B- C 2")
        XCTAssertEqual(LocalWallpaperWriter.folderName("..."), "Wallpaper")
    }

    func testAPackagePathOutsideTheFolderIsRefused() {
        XCTAssertThrowsError(try LocalWallpaperWriter().save(
            .init(directory: source, sceneFile: "scene.json", packageFiles: ["../escape.txt": Data()], packageName: nil),
            scene: Fixtures.sceneData, title: "Bad", into: library)) { error in
            XCTAssertEqual(error as? LocalWallpaperWriter.WriteError, .unsafePath("../escape.txt"))
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: library.path), [], "nothing is left behind")
    }
}
