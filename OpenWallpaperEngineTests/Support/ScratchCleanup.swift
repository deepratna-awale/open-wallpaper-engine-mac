import Foundation

/// Removes a test's scratch file or folder if it is there, ignoring a failure, so cleanup in a
/// `defer` never hides the error the test is reporting.
func removeScratch(_ url: URL) {
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    do {
        try FileManager.default.removeItem(at: url)
    } catch {
        // Scratch only: a leftover in the temporary folder is harmless.
    }
}
