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
/// A display gets probes the first time it is asked about, and keeps them while it is among the
/// displays kept, covered or not, so switching between a covered and an uncovered Space doesn't
/// rebuild hundreds of windows. When its visible area changes the probes move, and only the
/// difference is added or closed; probes no longer kept are closed a few at a time. A probe
/// counts as hidden until the window server says otherwise, so it can only keep a display
/// drawing, never pause one.
final class SeeThroughProbes: @unchecked Sendable {
    /// The probes of one display: their window-list points and what the window server shows.
    private struct Placed {
        var visibleFrame: CGRect
        var probes: [DesktopProbe]
    }

    // `lock` guards `wanted` and `placed`; the rest is the main thread's.
    private let lock = NSLock()
    private var wanted: [String: CGRect] = [:]
    /// The main display's frame among the displays last kept: a probe's place depends on it.
    private var wantedMain: CGRect?
    private var placed: [String: Placed] = [:]
    private var grids: [String: [NSWindow]] = [:]
    /// Each probe window's display and place in its grid.
    private var slots: [ObjectIdentifier: (display: String, index: Int)] = [:]
    /// The main display's height the grids were placed for: windows are placed from its top.
    private var gridsMainHeight: CGFloat = 0
    /// Probes no longer needed, waiting to be closed.
    private var closing: [NSWindow] = []
    private var observer: NSObjectProtocol?

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// What the probes over `displays` show now, by display; a display whose probes are still
    /// being placed is left out. Displays in `kept` that already have probes keep them; probes
    /// over any other display are removed. Any thread.
    func probes(on displays: [DesktopDisplay], keeping kept: [DesktopDisplay]) -> [String: [DesktopProbe]] {
        let asked = Set(displays.map(\.id))
        var frames: [String: CGRect] = [:]
        for display in kept + displays where frames[display.id] == nil { frames[display.id] = display.visibleFrame }
        let main = (kept + displays).first { $0.frame.origin == .zero }?.frame
        let (changed, answer) = lock.withLock { () -> (Bool, [String: [DesktopProbe]]) in
            var request: [String: CGRect] = [:]
            for (id, frame) in frames where asked.contains(id) || wanted[id] != nil { request[id] = frame }
            let changed = request != wanted || (!request.isEmpty && main != wantedMain)
            wanted = request
            wantedMain = main
            var answer: [String: [DesktopProbe]] = [:]
            for id in asked {
                if let probes = placed[id], probes.visibleFrame == request[id] { answer[id] = probes.probes }
            }
            return (changed, answer)
        }
        if changed {
            DispatchQueue.main.async { [self] in MainActor.assumeIsolated { place() } }
        }
        return answer
    }

    /// Puts probes over the displays asked about, moves those whose display's visible area
    /// changed, and takes them off the others. Main thread.
    @MainActor
    private func place() {
        let request = lock.withLock { wanted }
        let mainHeight = NSScreen.screens.first?.frame.maxY ?? 0
        let mainMoved = mainHeight != gridsMainHeight
        gridsMainHeight = mainHeight
        for id in Array(grids.keys) where request[id] == nil {
            close(grids.removeValue(forKey: id) ?? [])
            lock.withLock { placed[id] = nil }
        }
        for (id, visibleFrame) in request {
            guard mainMoved || lock.withLock({ placed[id]?.visibleFrame }) != visibleFrame else { continue }
            let points = DesktopWindowLayout.probePoints(of: DesktopDisplay(id: id, frame: visibleFrame, visibleFrame: visibleFrame))
            var windows = grids[id] ?? []
            if windows.count > points.count {
                close(Array(windows[points.count...]))
                windows.removeLast(windows.count - points.count)
            }
            for (window, point) in zip(windows, points) { window.setFrameOrigin(Self.origin(of: point, mainHeight: mainHeight)) }
            windows += points.dropFirst(windows.count).map { Self.makeProbe(at: $0, mainHeight: mainHeight) }
            grids[id] = windows
            lock.withLock { placed[id] = Placed(visibleFrame: visibleFrame, probes: points.map { DesktopProbe(point: $0, visible: false) }) }
        }
        slots = [:]
        for (id, windows) in grids {
            for (index, window) in windows.enumerated() { slots[ObjectIdentifier(window)] = (id, index) }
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
                guard let self, let slot = self.slots[ObjectIdentifier(window)] else { return }
                let visible = window.occlusionState.contains(.visible)
                self.lock.withLock {
                    guard self.placed[slot.display]?.probes.indices.contains(slot.index) == true else { return }
                    self.placed[slot.display]?.probes[slot.index].visible = visible
                }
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

    /// How many probes are closed per turn of the main run loop: closing hundreds at once stalls it
    /// for seconds.
    static let closeBatch = 16

    /// Closes `windows`, `closeBatch` per turn of the main run loop. Main thread.
    @MainActor
    private func close(_ windows: [NSWindow]) {
        let draining = !closing.isEmpty
        closing += windows
        if !draining { closeBatchNow() }
    }

    /// Closes the next `closeBatch` probes waiting to be closed. Main thread.
    @MainActor
    private func closeBatchNow() {
        let batch = closing.prefix(Self.closeBatch)
        closing.removeFirst(batch.count)
        batch.forEach { $0.close() }
        guard !closing.isEmpty else { return }
        DispatchQueue.main.async { [self] in MainActor.assumeIsolated { closeBatchNow() } }
    }

    /// The level of the probes: above the wallpaper windows whether they sit below the desktop
    /// icons or above them (Hide Desktop Icons), and above the icons, far below any app window.
    static let level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 2)
    /// A probe's side, in points.
    static let side: CGFloat = 4

    /// A probe at `point` (window-list coordinates: y down from the top of the main display).
    @MainActor
    private static func makeProbe(at point: CGPoint, mainHeight: CGFloat) -> NSWindow {
        let rect = NSRect(origin: origin(of: point, mainHeight: mainHeight), size: NSSize(width: side, height: side))
        let probe = ProbeWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        probe.isOpaque = false
        probe.backgroundColor = .clear
        probe.hasShadow = false
        probe.ignoresMouseEvents = true
        probe.sharingType = .none
        probe.isReleasedWhenClosed = false
        probe.level = level
        probe.collectionBehavior = [.stationary, .canJoinAllSpaces, .ignoresCycle]
        // AppKit's default animates every probe that is ordered in or closed on its own thread.
        probe.animationBehavior = .none
        probe.orderBack(nil)
        return probe
    }

    /// The origin of the probe at `point` (window-list coordinates), in screen coordinates.
    private static func origin(of point: CGPoint, mainHeight: CGFloat) -> NSPoint {
        NSPoint(x: point.x - side / 2, y: mainHeight - point.y - side / 2)
    }
}

/// A see-through probe's window, so its occlusion notifications are told apart from other windows'.
private final class ProbeWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
