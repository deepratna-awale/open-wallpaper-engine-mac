import AppKit

/// "Check for see-through windows": asks the window server where the desktop of a covered display
/// still shows, so a display whose wallpaper shows through the windows over it keeps drawing.
///
/// The window list can't tell: a terminal with a see-through background reports an alpha of 1.
/// Over each covered display's visible area sits a grid of tiny, fully transparent, click-through
/// windows (`DesktopWindowLayout.probePoints`) just above the wallpaper and the desktop icons, and
/// the window server reports each one's `occlusionState`: it is hidden only while something opaque
/// is over it, so a window with a see-through, blurred or vibrant background leaves it showing.
/// No permission is needed and nothing on screen is read: only the public occlusion state.
///
/// Probes are placed only for the displays asked about, while they are covered, and removed when
/// no longer asked about. A probe counts as hidden until the window server says otherwise, so it
/// can only keep a display drawing, never pause one.
final class SeeThroughProbes: @unchecked Sendable {
    /// The probes of one display: their window-list points and what the window server shows.
    private struct Placed {
        var visibleFrame: CGRect
        var probes: [DesktopProbe]
    }

    // `lock` guards `wanted` and `placed`; `grids` and `observer` are the main thread's.
    private let lock = NSLock()
    private var wanted: [String: CGRect] = [:]
    private var placed: [String: Placed] = [:]
    private var grids: [String: [NSWindow]] = [:]
    private var observer: NSObjectProtocol?

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// What the probes over `displays` show now, by display; a display whose probes are still
    /// being placed is left out. Probes over displays not asked about are removed. Any thread.
    func probes(on displays: [DesktopDisplay]) -> [String: [DesktopProbe]] {
        var request: [String: CGRect] = [:]
        for display in displays where request[display.id] == nil { request[display.id] = display.visibleFrame }
        let (changed, answer) = lock.withLock { () -> (Bool, [String: [DesktopProbe]]) in
            let changed = request != wanted
            wanted = request
            var answer: [String: [DesktopProbe]] = [:]
            for (id, frame) in request {
                if let probes = placed[id], probes.visibleFrame == frame { answer[id] = probes.probes }
            }
            return (changed, answer)
        }
        if changed {
            DispatchQueue.main.async { [self] in MainActor.assumeIsolated { place() } }
        }
        return answer
    }

    /// Puts probes over the displays asked about and takes them off the others. Main thread.
    @MainActor
    private func place() {
        let request = lock.withLock { wanted }
        let mainHeight = NSScreen.screens.first?.frame.maxY ?? 0
        for (id, windows) in grids {
            let frame = lock.withLock { placed[id]?.visibleFrame }
            guard request[id] == nil || request[id] != frame else { continue }
            windows.forEach { $0.close() }
            grids[id] = nil
            lock.withLock { placed[id] = nil }
        }
        for (id, visibleFrame) in request where grids[id] == nil {
            let display = DesktopDisplay(id: id, frame: visibleFrame, visibleFrame: visibleFrame)
            let points = DesktopWindowLayout.probePoints(of: display)
            grids[id] = points.map { Self.makeProbe(at: $0, mainHeight: mainHeight) }
            lock.withLock { placed[id] = Placed(visibleFrame: visibleFrame, probes: points.map { DesktopProbe(point: $0, visible: false) }) }
        }
        startObserving()
        // The states of probes the window server already placed; the rest arrive as notifications.
        for id in grids.keys { refresh(id) }
    }

    /// Follows every probe's occlusion state (one observer for all of them). Main thread.
    @MainActor
    private func startObserving() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                          object: nil, queue: .main) { [weak self] note in
            guard let window = note.object as? NSWindow, window is ProbeWindow else { return }
            MainActor.assumeIsolated {
                guard let self, let id = self.grids.first(where: { $0.value.contains(window) })?.key else { return }
                self.refresh(id)
            }
        }
    }

    /// Reads the occlusion state of display `id`'s probes. Main thread.
    @MainActor
    private func refresh(_ id: String) {
        guard let windows = grids[id] else { return }
        let visible = windows.map { $0.occlusionState.contains(.visible) }
        lock.withLock {
            guard var entry = placed[id], entry.probes.count == visible.count else { return }
            for index in entry.probes.indices { entry.probes[index].visible = visible[index] }
            placed[id] = entry
        }
    }

    /// The level of the probes: above the wallpaper windows whether they sit below the desktop
    /// icons or above them (Hide Desktop Icons), and above the icons, far below any app window.
    static let level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 2)
    /// A probe's side, in points.
    static let side: CGFloat = 4

    /// A probe at `point` (window-list coordinates: y down from the top of the main display).
    @MainActor
    private static func makeProbe(at point: CGPoint, mainHeight: CGFloat) -> NSWindow {
        let rect = NSRect(x: point.x - side / 2, y: mainHeight - point.y - side / 2, width: side, height: side)
        let probe = ProbeWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        probe.isOpaque = false
        probe.backgroundColor = .clear
        probe.hasShadow = false
        probe.ignoresMouseEvents = true
        probe.sharingType = .none
        probe.isReleasedWhenClosed = false
        probe.level = level
        probe.collectionBehavior = [.stationary, .canJoinAllSpaces, .ignoresCycle]
        probe.orderBack(nil)
        return probe
    }
}

/// A see-through probe's window, so its occlusion notifications are told apart from other windows'.
private final class ProbeWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
