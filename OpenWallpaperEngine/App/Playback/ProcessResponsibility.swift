import Darwin

/// Which processes play this app's sound. Wallpapers' sound doesn't all come from the app's own
/// process: WebKit plays web pages and WebM videos in its GPU process, and Chromium in the
/// helper's audio service. Those helpers run on the app's behalf, so macOS makes the app the
/// process responsible for them, as it does for TCC; another app's WebKit helpers (Safari's,
/// Mail's) are that app's. A build started from Xcode or a terminal has that app as its own
/// responsible process, which its helpers then share.
///
/// `responsibility_get_pid_responsible_for_pid` has no header; without it only the app's own
/// process counts as its sound.
enum ProcessResponsibility {
    private typealias ResponsiblePID = @convention(c) (pid_t) -> pid_t

    /// Resolved once; immutable afterwards.
    private static let responsiblePID: ResponsiblePID? = {
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let symbol = dlsym(defaultHandle, "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: ResponsiblePID.self)
    }()

    /// The process macOS holds responsible for `pid`; nil when that can't be read (the process
    /// quit, or the call is missing).
    static func responsiblePID(for pid: pid_t) -> pid_t? {
        guard let responsiblePID else { return nil }
        let responsible = responsiblePID(pid)
        return responsible > 0 ? responsible : nil
    }

    /// `pid` is `ownPID`, or a helper running on its behalf.
    static func belongs(_ pid: pid_t, to ownPID: pid_t) -> Bool {
        if pid == ownPID { return true }
        let owner = responsiblePID(for: ownPID) ?? ownPID
        return pid != owner && responsiblePID(for: pid) == owner
    }
}
