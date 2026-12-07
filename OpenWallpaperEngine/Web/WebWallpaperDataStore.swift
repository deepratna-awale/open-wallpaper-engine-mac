import CryptoKit
import Foundation
import WebKit

/// Each web wallpaper's own website data (localStorage, IndexedDB, cookies, caches), kept by its
/// folder. Pages keep the origin they need (`owe-wallpaper://local`, or https for remote embeds),
/// and the displays showing one wallpaper share its data as they share its process
/// (`WebProcessGroup`). WebKit keeps it on disk; Chromium in memory while a page uses it.
enum WebWallpaperDataStore {
    /// The store's identifier for the wallpaper in `directory`: a name-based UUID of its path, so
    /// the same folder always finds the same store.
    static func identifier(for directory: URL) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(directory.standardizedFileURL.path.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x80 // version 8: custom
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 9562 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// The WebKit store of the wallpaper in `directory`.
    @MainActor
    static func store(for directory: URL) -> WKWebsiteDataStore {
        WKWebsiteDataStore(forIdentifier: identifier(for: directory))
    }

    /// Removes a deleted wallpaper's WebKit store. WebKit refuses while a page still uses it, so
    /// this waits for the displays to let the wallpaper go first.
    @MainActor
    static func remove(for directory: URL, after delay: Duration = .seconds(3)) {
        let identifier = identifier(for: directory)
        Task { @MainActor in
            try? await Task.sleep(for: delay)
            do {
                try await WKWebsiteDataStore.remove(forIdentifier: identifier)
            } catch {
                // A wallpaper that never played in WebKit has no store to remove.
                OWELog.debug(.web, "Can't remove the website data of \(directory.lastPathComponent): \(error)")
            }
        }
    }
}
