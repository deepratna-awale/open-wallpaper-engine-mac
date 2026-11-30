import XCTest
@testable import WEFormat

/// Values `JSONSerialization` raises on (which would stop the app) come back as Swift errors.
final class CheckedJSONSerializationTests: XCTestCase {
    func testNonFiniteNumbersThrowWithTheirPath() {
        XCTAssertThrowsError(try CheckedJSONSerialization.data(withJSONObject: ["position": 12.0, "duration": Double.infinity]))
        XCTAssertEqual(CheckedJSONSerialization.firstInvalidValue(in: ["timeline": ["duration": Double.infinity]])?.path,
                       "$.timeline.duration")
        XCTAssertEqual(CheckedJSONSerialization.firstInvalidValue(in: [1.0, Double.nan])?.path, "$[1]")
        XCTAssertEqual(CheckedJSONSerialization.firstInvalidValue(in: [Float.infinity] as [Any])?.path, "$[0]")
        XCTAssertEqual(CheckedJSONSerialization.firstInvalidValue(in: ["v": NSNumber(value: -Double.infinity)])?.path, "$.v")
    }

    func testOtherValuesJSONCantCarryThrow() {
        XCTAssertEqual(CheckedJSONSerialization.firstInvalidValue(in: ["date": Date()])?.path, "$.date")
        XCTAssertNotNil(CheckedJSONSerialization.firstInvalidValue(in: [1: "one"] as [AnyHashable: Any]))
        XCTAssertNotNil(CheckedJSONSerialization.firstInvalidValue(in: "text"), "a top-level scalar needs fragments")
        XCTAssertThrowsError(try CheckedJSONSerialization.data(withJSONObject: 1.5))
    }

    func testValidObjectsWriteAsJSONSerializationDoes() throws {
        let optional: Int? = nil
        let object: [String: Any] = ["a": 1, "b": true, "c": "text", "d": NSNull(), "e": [1.5, "x"],
                                     "f": ["g": Float(2)], "h": optional as Any]
        XCTAssertNil(CheckedJSONSerialization.firstInvalidValue(in: object))
        XCTAssertEqual(try CheckedJSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
                       try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
        let fragment = try CheckedJSONSerialization.data(withJSONObject: "a/b", options: [.fragmentsAllowed, .withoutEscapingSlashes])
        XCTAssertEqual(String(decoding: fragment, as: UTF8.self), "\"a/b\"")
    }
}
