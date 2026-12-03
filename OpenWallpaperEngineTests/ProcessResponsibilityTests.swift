import XCTest
@testable import OpenWallpaperEngine

/// `ProcessResponsibility`: which processes play this app's sound for "Other Application Playing
/// Audio" and Application Rules' "is playing audio".
final class ProcessResponsibilityTests: XCTestCase {
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    func testOwnProcessBelongs() {
        XCTAssertTrue(ProcessResponsibility.belongs(ownPID, to: ownPID))
    }

    func testChildProcessBelongs() throws {
        try XCTSkipIf(ProcessResponsibility.responsiblePID(for: ownPID) == nil, "No responsibility call on this system")
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["5"]
        try child.run()
        defer { child.terminate() }
        XCTAssertTrue(ProcessResponsibility.belongs(child.processIdentifier, to: ownPID))
    }

    func testSystemProcessDoesNotBelong() {
        XCTAssertFalse(ProcessResponsibility.belongs(1, to: ownPID))
    }
}
