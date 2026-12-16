import Foundation
import XCTest
@testable import WEFormat

final class UserPropertyStringTests: XCTestCase {
    func testBooleansNumbersAndStrings() {
        XCTAssertEqual(sceneUserPropertyString(true as NSNumber), "true")
        XCTAssertEqual(sceneUserPropertyString(false as NSNumber), "false")
        XCTAssertEqual(sceneUserPropertyString(3 as NSNumber), "3")
        XCTAssertEqual(sceneUserPropertyString(0.5 as NSNumber), "0.5")
        XCTAssertEqual(sceneUserPropertyString("0.2 0.4 1"), "0.2 0.4 1")
    }
}
