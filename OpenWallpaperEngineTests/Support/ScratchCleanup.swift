import Foundation

/// Removes a test's scratch file or folder, if it is there; a failure to remove it is ignored.
///
/// For `defer` blocks on a throwing path. Built with Swift 6.2 (Xcode 26.3),
/// `defer { try? FileManager.default.removeItem(at: url) }` replaces the error the function is
/// already throwing with the removal's own when `url` was never made, so the test reports
/// "couldn't be removed" instead of what went wrong. Nothing is thrown here, and nothing is
/// attempted for a path that isn't there.
func removeScratch(_ url: URL) {
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    do {
        try FileManager.default.removeItem(at: url)
    } catch {
        // Scratch only: a leftover in the temporary folder is harmless.
    }
}
