import Foundation
import Observation
import WEFormat

/// The wallpaper folders in the app's Documents folder, which the Files app shows under
/// On My iPad › Open Wallpaper Engine. Folders arrive there from Files, from a Mac over Finder,
/// or through Import.
@MainActor
@Observable
final class WallpaperLibrary {
    private(set) var wallpapers: [LibraryWallpaper] = []
    private(set) var isImporting = false
    /// The folders the last import couldn't add.
    var importFailures: [String] = []

    let folder: URL

    init(folder: URL = .documentsDirectory) {
        self.folder = folder
        reload()
    }

    func reload() {
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        wallpapers = entries.compactMap { LibraryWallpaper(folder: $0) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func wallpaper(named name: String) -> LibraryWallpaper? {
        wallpapers.first { $0.folder.lastPathComponent == name }
    }

    /// Copies wallpaper folders picked in Files into the library.
    func importFolders(_ urls: [URL]) async {
        isImporting = true
        let destination = folder
        let failures = await Task.detached { Self.copy(urls, into: destination) }.value
        isImporting = false
        reload()
        importFailures = failures
    }

    func delete(_ wallpaper: LibraryWallpaper) throws {
        try FileManager.default.removeItem(at: wallpaper.folder)
        reload()
    }

    nonisolated private static func copy(_ urls: [URL], into destination: URL) -> [String] {
        var failures: [String] = []
        let fileManager = FileManager.default
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard WEProjectFile.exists(in: url) else {
                failures.append(url.lastPathComponent)
                continue
            }
            do {
                try fileManager.copyItem(at: url, to: uniqueDestination(for: url.lastPathComponent, in: destination))
            } catch {
                failures.append(url.lastPathComponent)
            }
        }
        return failures
    }

    nonisolated private static func uniqueDestination(for name: String, in folder: URL) -> URL {
        var candidate = folder.appending(path: name, directoryHint: .isDirectory)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = folder.appending(path: "\(name) \(index)", directoryHint: .isDirectory)
            index += 1
        }
        return candidate
    }
}
