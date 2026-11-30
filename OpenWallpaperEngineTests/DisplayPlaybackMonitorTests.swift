import AppKit
import Combine
import XCTest
@testable import OpenWallpaperEngine

/// `DisplayPlaybackMonitor` over injected windows and displays: it evaluates the rules per display,
/// hands on only changes, and looks at the desktop on a timer only while a rule needs it.
@MainActor
final class DisplayPlaybackMonitorTests: XCTestCase {
    private final class Desktop {
        var windows: [DesktopWindow] = []
        var frontmost: pid_t?
        var audio = false
        var battery = false
        var windowReads = 0
        var evaluations = 0
        /// What the see-through probes report, the displays they were asked about, and the
        /// displays whose probes are kept.
        var probes: [String: [DesktopProbe]] = [:]
        var probeQueries: [[String]] = []
        var probesKept: [[String]] = []
        let displays = [
            DesktopDisplay(id: "1", frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                           visibleFrame: CGRect(x: 0, y: 25, width: 1920, height: 1055)),
            DesktopDisplay(id: "2", frame: CGRect(x: 1920, y: 0, width: 1920, height: 1080),
                           visibleFrame: CGRect(x: 1920, y: 25, width: 1920, height: 1055)),
        ]
    }

    private var desktop = Desktop()
    private var applied: [[String: DisplayPlayback]] = []
    private var monitor: DisplayPlaybackMonitor!

    override func setUp() async throws {
        try await super.setUp()
        desktop = Desktop()
        applied = []
        monitor = makeMonitor(scanQueue: nil)
    }

    private func makeSources() -> DisplayPlaybackSources {
        let desktop = desktop
        return DisplayPlaybackSources(
            windows: { desktop.windowReads += 1; return desktop.windows },
            displays: { desktop.evaluations += 1; return desktop.displays },
            frontmostPID: { desktop.frontmost },
            ownPID: 1,
            otherApplicationPlayingAudio: { _ in desktop.audio },
            onBattery: { desktop.battery },
            seeThroughProbes: { displays, kept in
                desktop.probeQueries.append(displays.map(\.id))
                desktop.probesKept.append(kept.map(\.id))
                return desktop.probes
            })
    }

    private func makeMonitor(scanQueue: DispatchQueue?) -> DisplayPlaybackMonitor {
        DisplayPlaybackMonitor(sources: makeSources(), scanQueue: scanQueue) { [weak self] in self?.applied.append($0) }
    }

    /// Runs the main run loop until `condition` holds or `timeout` passes.
    override func tearDown() async throws {
        monitor.stop()
        monitor = nil
        try await super.tearDown()
    }

    func testAFocusedAppOnTheRightDisplayPausesOnlyThatDisplay() {
        monitor.setRules(PlaybackRules(focused: .pause))
        XCTAssertEqual(applied.last, ["1": .run, "2": .run])
        desktop.frontmost = 100
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: CGRect(x: 2200, y: 200, width: 800, height: 600))]
        monitor.evaluate()
        XCTAssertEqual(applied.last, ["1": .run, "2": .pause])
        // The window moves to the left display.
        desktop.windows[0].bounds.origin.x = 200
        monitor.evaluate()
        XCTAssertEqual(applied.last, ["1": .pause, "2": .run])
    }

    func testUnchangedStatesAreNotHandedOnAgain() {
        monitor.setRules(PlaybackRules(focused: .pause))
        monitor.evaluate()
        monitor.evaluate()
        XCTAssertEqual(applied.count, 1)
    }

    func testWindowsAreReadOnlyWhileAWindowRuleIsOn() {
        monitor.setRules(PlaybackRules(onBattery: .pause))
        XCTAssertEqual(desktop.windowReads, 0)
        XCTAssertFalse(monitor.isPolling, "the battery rule follows IOKit's notification, not a timer")
        monitor.setRules(PlaybackRules(fullscreen: .stop))
        XCTAssertGreaterThan(desktop.windowReads, 0)
        XCTAssertTrue(monitor.isPolling)
        monitor.setRules(PlaybackRules())
        XCTAssertFalse(monitor.isPolling)
    }

    func testNoPollingWhileTheDisplaysSleep() {
        monitor.setRules(PlaybackRules(playingAudio: .mute, displayAsleep: .stop))
        XCTAssertTrue(monitor.isPolling)
        monitor.setDisplaysAsleep(true)
        XCTAssertFalse(monitor.isPolling)
        XCTAssertEqual(applied.last, ["1": .stop, "2": .stop])
        monitor.setDisplaysAsleep(false)
        XCTAssertTrue(monitor.isPolling)
        XCTAssertEqual(applied.last, ["1": .run, "2": .run])
    }

    // MARK: - Lock and fast user switching

    /// A monitor following its own centers, where the test posts the system's notifications: the
    /// distributed ones would otherwise reach every process on the Mac.
    private final class SessionBox { var state = DesktopSessionState() }

    private func startSessionMonitor(session: SessionBox = SessionBox())
        -> (monitor: DisplayPlaybackMonitor, workspace: NotificationCenter, distributed: NotificationCenter) {
        monitor.stop()
        let workspace = NotificationCenter(), distributed = NotificationCenter()
        var sources = makeSources()
        sources.workspaceNotifications = workspace
        sources.distributedNotifications = distributed
        sources.session = { session.state }
        let sessionMonitor = DisplayPlaybackMonitor(sources: sources, scanQueue: nil) { [weak self] in self?.applied.append($0) }
        sessionMonitor.start(settings: Just(GlobalSettings()))
        monitor = sessionMonitor
        return (sessionMonitor, workspace, distributed)
    }

    func testLockingTheScreenPausesEveryDisplayUntilItUnlocks() {
        let (monitor, _, distributed) = startSessionMonitor()
        XCTAssertEqual(applied.last, ["1": .run, "2": .run])
        distributed.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        spin { applied.last == ["1": .pause, "2": .pause] }
        XCTAssertEqual(applied.last, ["1": .pause, "2": .pause])
        XCTAssertTrue(monitor.sessionInactive)
        XCTAssertFalse(monitor.isPolling, "nobody sees the desktop, so the windows aren't looked at")
        distributed.post(name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
        spin { applied.last == ["1": .run, "2": .run] }
        XCTAssertEqual(applied.last, ["1": .run, "2": .run])
    }

    func testSwitchingToAnotherUserPausesEveryDisplayUntilSwitchingBack() {
        let (monitor, workspace, _) = startSessionMonitor()
        workspace.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        spin { applied.last == ["1": .pause, "2": .pause] }
        XCTAssertEqual(applied.last, ["1": .pause, "2": .pause])
        workspace.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        spin { applied.last == ["1": .run, "2": .run] }
        XCTAssertEqual(applied.last, ["1": .run, "2": .run])
        XCTAssertFalse(monitor.sessionInactive)
    }

    /// Lock and session combine: switching back to a still-locked screen stays paused, and the
    /// lock's pause combines with the rules as any other (the stricter wins, and they come back).
    func testLockAndSessionCombineWithTheRules() {
        let session = SessionBox()
        let (monitor, workspace, distributed) = startSessionMonitor(session: session)
        monitor.setRules(PlaybackRules(displayAsleep: .stop))
        distributed.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        workspace.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        spin { applied.last == ["1": .pause, "2": .pause] }
        monitor.setDisplaysAsleep(true)
        XCTAssertEqual(applied.last, ["1": .stop, "2": .stop])
        monitor.setDisplaysAsleep(false)
        XCTAssertEqual(applied.last, ["1": .pause, "2": .pause])
        // Back to this session; the window server says the screen is still locked.
        session.state = DesktopSessionState(screenLocked: true, active: true)
        workspace.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        spin { monitor.session.active }
        XCTAssertTrue(monitor.session.screenLocked)
        XCTAssertEqual(applied.last, ["1": .pause, "2": .pause])
        distributed.post(name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
        spin { applied.last == ["1": .run, "2": .run] }
        XCTAssertEqual(applied.last, ["1": .run, "2": .run])
    }

    /// Started while the screen is locked (the app launched at login before unlocking): paused.
    func testStartingOnALockedScreenPauses() {
        let session = SessionBox()
        session.state = DesktopSessionState(screenLocked: true, active: true)
        _ = startSessionMonitor(session: session)
        XCTAssertEqual(applied.last, ["1": .pause, "2": .pause])
    }

    func testAudioAndBatteryActOnEveryDisplay() {
        desktop.audio = true
        desktop.battery = true
        monitor.setRules(PlaybackRules(playingAudio: .mute))
        XCTAssertEqual(applied.last, ["1": .mute, "2": .mute])
        monitor.setRules(PlaybackRules(onBattery: .pause))
        XCTAssertEqual(applied.last, ["1": .pause, "2": .pause])
    }

    func testBurstsOfEventsEvaluateOnce() {
        monitor.setRules(PlaybackRules(onBattery: .pause))  // no polling to interfere
        let evaluations = desktop.evaluations
        for _ in 0..<20 { monitor.setNeedsEvaluation() }
        let done = expectation(description: "evaluated")
        DispatchQueue.main.asyncAfter(deadline: .now() + DisplayPlaybackMonitor.throttle * 3) { done.fulfill() }
        wait(for: [done], timeout: 2)
        XCTAssertEqual(desktop.evaluations, evaluations + 1)
    }

    // MARK: - Off the main thread

    func testTheWindowListIsReadOffTheMainThread() {
        monitor.stop()
        let desktop = desktop
        var sources = makeSources()
        let readOnMain = LockedFlag()
        sources.windows = {
            if Thread.isMainThread { readOnMain.set() }
            return desktop.windows
        }
        monitor = DisplayPlaybackMonitor(sources: sources, scanQueue: DispatchQueue(label: "test.scan")) { [weak self] in
            self?.applied.append($0)
        }
        desktop.frontmost = 100
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: CGRect(x: 2200, y: 200, width: 800, height: 600))]
        monitor.setRules(PlaybackRules(focused: .pause))
        spin { !applied.isEmpty }
        XCTAssertEqual(applied.last, ["1": .run, "2": .pause])
        XCTAssertFalse(readOnMain.value, "the window list must be read on the scan queue")
    }

    func testAMovedWindowIsNoticedByThePollWithoutAnEvent() {
        monitor.stop()
        monitor = makeMonitor(scanQueue: DispatchQueue(label: "test.scan"))
        desktop.frontmost = 100
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: CGRect(x: 2200, y: 200, width: 800, height: 600))]
        monitor.setRules(PlaybackRules(focused: .pause))
        spin { applied.last == ["1": .run, "2": .pause] }
        XCTAssertTrue(monitor.isPolling)
        // No notification: only the timer on the scan queue can see the window move.
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: CGRect(x: 200, y: 200, width: 800, height: 600))]
        spin { applied.last == ["1": .pause, "2": .run] }
        XCTAssertEqual(applied.last, ["1": .pause, "2": .run])
    }

    func testAnUnchangedDesktopDoesNotWakeTheMainThread() {
        monitor.stop()
        monitor = makeMonitor(scanQueue: DispatchQueue(label: "test.scan"))
        monitor.setRules(PlaybackRules(fullscreen: .stop))
        spin { !applied.isEmpty }
        let evaluations: Int = desktop.evaluations
        let reads: Int = desktop.windowReads
        // Several poll intervals: the scan queue keeps reading, the main thread evaluates nothing.
        spin(for: DisplayPlaybackMonitor.pollInterval * 4)
        XCTAssertEqual(desktop.evaluations, evaluations)
        XCTAssertGreaterThan(desktop.windowReads, reads)
        XCTAssertEqual(applied.count, 1)
    }

    func testAStaleScanDoesNotOverwriteANewerAnswer() {
        monitor.stop()
        let gate = DispatchSemaphore(value: 0)
        let queue = DispatchQueue(label: "test.scan")
        monitor = makeMonitor(scanQueue: queue)
        queue.async { gate.wait() }  // holds the first scan back
        desktop.audio = true
        monitor.setRules(PlaybackRules(playingAudio: .mute))
        monitor.setRules(PlaybackRules(onBattery: .pause))
        gate.signal()
        spin { !applied.isEmpty }
        spin(for: 0.2)
        XCTAssertEqual(applied, [["1": .run, "2": .run]], "only the latest rules' answer is applied")
    }

    /// With "Applications Cover the Display" on Pause, the displays windows tile are handed on,
    /// and the monitor polls for windows moving away even with every other rule off.
    func testCoveredDisplaysAreHandedOn() {
        var covered: [Set<String>] = []
        monitor = DisplayPlaybackMonitor(sources: makeSources(), scanQueue: nil,
                                         onCoverage: { covered.append($0) }, apply: { [weak self] in self?.applied.append($0) })
        monitor.setRules(PlaybackRules())
        XCTAssertFalse(monitor.isPolling)
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: CGRect(x: 1920, y: 25, width: 960, height: 1055)),
                           DesktopWindow(ownerPID: 200, bounds: CGRect(x: 2880, y: 25, width: 960, height: 1055))]
        monitor.evaluate()
        XCTAssertEqual(covered, [], "Keep Running doesn't follow coverage")
        monitor.setRules(PlaybackRules(covered: .pause))
        XCTAssertTrue(monitor.isPolling)
        XCTAssertEqual(covered, [["2"]])
        XCTAssertEqual(applied.last, ["1": .run, "2": .run], "covering isn't a playback rule")
        desktop.windows.removeLast()
        monitor.evaluate()
        XCTAssertEqual(covered, [["2"], []])
    }

    /// Back on Keep Running, a covered display is handed on as uncovered and the poll stops.
    func testKeepRunningUncoversADisplay() {
        var covered: [Set<String>] = []
        monitor = DisplayPlaybackMonitor(sources: makeSources(), scanQueue: nil,
                                         onCoverage: { covered.append($0) }, apply: { [weak self] in self?.applied.append($0) })
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: desktop.displays[0].visibleFrame)]
        monitor.setRules(PlaybackRules(covered: .pause))
        XCTAssertEqual(covered, [["1"]])
        monitor.setRules(PlaybackRules(covered: .keepRunning))
        XCTAssertEqual(covered, [["1"], []])
        XCTAssertFalse(monitor.isPolling)
    }

    /// With "Check for see-through windows" on, only covered displays are asked about, every
    /// display keeps the probes it has, and a display whose probes show the desktop through its
    /// windows stays uncovered. Turning it off removes the probes.
    func testSeeThroughWindowsKeepADisplayUncovered() {
        var covered: [Set<String>] = []
        monitor = DisplayPlaybackMonitor(sources: makeSources(), scanQueue: nil,
                                         onCoverage: { covered.append($0) }, apply: { [weak self] in self?.applied.append($0) })
        let right = desktop.displays[1]
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: right.visibleFrame, id: 5),
                           DesktopWindow(ownerPID: 300, bounds: CGRect(x: 100, y: 100, width: 400, height: 300), id: 8)]
        monitor.setRules(PlaybackRules(covered: .pause, seesThroughWindows: true))
        XCTAssertEqual(covered, [["2"]], "until the probes are placed, the display is covered")
        XCTAssertEqual(desktop.probeQueries.last, ["2"])
        XCTAssertEqual(desktop.probesKept.last, desktop.displays.map(\.id))
        desktop.probes = ["2": DesktopWindowLayout.probePoints(of: right).map { DesktopProbe(point: $0, visible: false) }]
        monitor.evaluate()
        XCTAssertEqual(covered, [["2"]], "probes hidden under an opaque window")
        desktop.probes = ["2": DesktopWindowLayout.probePoints(of: right).map { DesktopProbe(point: $0, visible: true) }]
        monitor.evaluate()
        XCTAssertEqual(covered, [["2"], []])
        monitor.setRules(PlaybackRules(covered: .pause, seesThroughWindows: false))
        XCTAssertEqual(covered, [["2"], [], ["2"]])
        XCTAssertEqual(desktop.probeQueries.last, [], "no probes")
        XCTAssertEqual(desktop.probesKept.last, [])
    }

    /// A display that is no longer covered (a switch to an uncovered Space) isn't asked about,
    /// but keeps its probes for when it is covered again.
    func testProbesAreKeptWhenADisplayIsUncovered() {
        monitor = DisplayPlaybackMonitor(sources: makeSources(), scanQueue: nil,
                                         onCoverage: { _ in }, apply: { [weak self] in self?.applied.append($0) })
        let right = desktop.displays[1]
        desktop.windows = [DesktopWindow(ownerPID: 100, bounds: right.visibleFrame, id: 5)]
        monitor.setRules(PlaybackRules(covered: .pause, seesThroughWindows: true))
        XCTAssertEqual(desktop.probeQueries.last, ["2"])
        desktop.windows = []
        monitor.evaluate()
        XCTAssertEqual(desktop.probeQueries.last, [])
        XCTAssertEqual(desktop.probesKept.last, desktop.displays.map(\.id))
    }
}

/// The real probes: placed over the displays asked about, reported once placed, kept while their
/// display is kept, moved with it, and removed.
@MainActor
final class SeeThroughProbesTests: XCTestCase {
    private func probeWindows() -> [NSWindow] {
        NSApp.windows.filter { $0.level == SeeThroughProbes.level && $0.isVisible }
    }

    /// Runs the main run loop until `condition` holds, for at most `timeout` seconds.
    private func wait(_ timeout: TimeInterval = 3, until condition: () -> Bool) {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }

    func testProbesArePlacedReportedKeptMovedAndRemoved() throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let display = DesktopDisplay(id: "main", frame: CGRect(origin: .zero, size: screen.frame.size),
                                     visibleFrame: CGRect(x: 0, y: 40, width: screen.frame.width, height: screen.frame.height - 80))
        let probes = SeeThroughProbes()
        XCTAssertTrue(probes.probes(on: [display], keeping: [display]).isEmpty, "placed on the main thread, reported from the next call")
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let placed = try XCTUnwrap(probes.probes(on: [display], keeping: [display])["main"])
        XCTAssertEqual(placed.map(\.point), DesktopWindowLayout.probePoints(of: display))
        let windows = Set(probeWindows().map(ObjectIdentifier.init))
        XCTAssertEqual(windows.count, placed.count)
        XCTAssertTrue(probeWindows().allSatisfy { $0.animationBehavior == .none })

        XCTAssertTrue(probes.probes(on: [], keeping: [display]).isEmpty, "not asked about")
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(Set(probeWindows().map(ObjectIdentifier.init)), windows, "kept, not rebuilt")
        XCTAssertEqual(probes.probes(on: [display], keeping: [display])["main"]?.map(\.point), placed.map(\.point),
                       "covered again: reported at once")

        var moved = display
        moved.visibleFrame = CGRect(x: 0, y: 25, width: screen.frame.width, height: screen.frame.height - 25)
        _ = probes.probes(on: [moved], keeping: [moved])
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let movedPoints = try XCTUnwrap(probes.probes(on: [moved], keeping: [moved])["main"]).map(\.point)
        XCTAssertEqual(movedPoints, DesktopWindowLayout.probePoints(of: moved))
        wait { probeWindows().count == movedPoints.count }
        let after = Set(probeWindows().map(ObjectIdentifier.init))
        XCTAssertEqual(after.count, movedPoints.count)
        XCTAssertEqual(after.intersection(windows).count, min(windows.count, movedPoints.count), "moved, not rebuilt")

        _ = probes.probes(on: [], keeping: [])
        wait { probeWindows().isEmpty }
        XCTAssertTrue(probeWindows().isEmpty)
    }

    /// A display that never was asked about gets no probes, even while it is kept.
    func testKeptDisplaysGetNoProbesUntilAskedAbout() throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let display = DesktopDisplay(id: "main", frame: CGRect(origin: .zero, size: screen.frame.size),
                                     visibleFrame: CGRect(origin: .zero, size: screen.frame.size))
        let probes = SeeThroughProbes()
        XCTAssertTrue(probes.probes(on: [], keeping: [display]).isEmpty)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertTrue(probeWindows().isEmpty)
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = false
    var value: Bool { lock.lock(); defer { lock.unlock() }; return _value }
    func set() { lock.lock(); _value = true; lock.unlock() }
}
