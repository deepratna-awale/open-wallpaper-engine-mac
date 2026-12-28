import Foundation
import XCTest
@testable import OpenWallpaperEngine

/// A wallpaper of the owner's live library, read the way the app reads it: its files come from its
/// `scene.pkg`, or from its folder when it has no package. Skips when the wallpaper isn't there.
struct LibraryWallpaper {
    let directory: URL
    let loader: SceneContentLoader

    init(_ id: String) throws {
        directory = LibrarySweepTests.libraryRoot.appending(path: id, directoryHint: .isDirectory)
        guard let data = FileManager.default.contents(atPath: directory.appending(path: "project.json").path) else {
            throw XCTSkip("\(id) isn't in the library")
        }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
        let project = try decodeTolerant(WEProject.self, from: Data(text.utf8))
        loader = SceneContentLoader(wallpaper: WEWallpaper(using: project, where: directory))
    }

    /// Its scene file, decoded.
    func scene() throws -> WEScene {
        try XCTUnwrap(loader.loadedScene, "\(directory.lastPathComponent): its scene didn't load")
    }

    /// One of its own files.
    func file(_ path: String) -> Data? {
        loader.wallpaperData(named: path, wallpaperDir: directory)
    }

    /// One of its models.
    func model(_ path: String) throws -> MDLModel {
        try MDLModel.load(path: path, package: loader.pkgParser, directory: directory)
    }

    /// Forgets the settings loading it stored.
    func removeStoredSettings() {
        Fixtures.removeStoredSettings(for: directory)
    }
}

/// Skips a live-library test that draws or builds materials when WE's assets (its shaders) aren't
/// set up: the library alone isn't enough to run it.
func skipUnlessWEAssets() throws {
    try XCTSkipUnless(FileManager.default.fileExists(atPath: ShaderVariantTests.weAssets.appending(path: "shaders").path),
                      "WE assets not present")
}
