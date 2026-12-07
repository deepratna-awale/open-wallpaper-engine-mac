import XCTest
@testable import OWETheming

/// A wallpaper's colour becomes the accent of the app's windows (links, toggles, selection, filled
/// buttons), so every colour a wallpaper can give must read in both appearances.
final class ReadableAccentTests: XCTestCase {
    private static let white = ThemeColor.white
    private static let darkWindow = ThemeColor(red: 0x1E / 255.0, green: 0x1E / 255.0, blue: 0x1E / 255.0)

    /// Every corner and edge of the sRGB cube, greys, pastels and deep shades.
    private static var samples: [ThemeColor] {
        let steps = [0.0, 0.1, 0.25, 0.5, 0.75, 0.9, 1.0]
        return steps.flatMap { r in steps.flatMap { g in steps.map { b in ThemeColor(red: r, green: g, blue: b) } } }
    }

    func testEveryColourReadsOnALightWindowAndUnderWhiteText() {
        for color in Self.samples {
            let accent = color.readableAccent(for: .light)
            XCTAssertGreaterThanOrEqual(accent.contrastRatio(with: Self.white), 4.5 - 1e-3, "\(color) → \(accent)")
        }
    }

    func testEveryColourReadsOnADarkWindowAndUnderWhiteText() {
        for color in Self.samples {
            let accent = color.readableAccent(for: .dark)
            XCTAssertGreaterThanOrEqual(accent.contrastRatio(with: Self.darkWindow), 4.5 - 1e-3, "\(color) → \(accent)")
            XCTAssertGreaterThanOrEqual(Self.white.contrastRatio(with: accent), 3 - 1e-3, "white on \(color) → \(accent)")
        }
    }

    func testAColourThatAlreadyReadsIsKept() {
        let blue = ThemeColor(red: 0, green: 0x40 / 255.0, blue: 0xDD / 255.0) // contrast 8.4:1 on white
        XCTAssertEqual(blue.readableAccent(for: .light), blue)
        let macBlueDark = ThemeColor(red: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1) // macOS's dark-mode blue
        XCTAssertEqual(macBlueDark.readableAccent(for: .dark), macBlueDark)
    }

    func testTheHueIsKept() {
        let yellow = ThemeColor(red: 1, green: 0.92, blue: 0.2)
        let pastelPink = ThemeColor(red: 1, green: 0.8, blue: 0.86)
        let navy = ThemeColor(red: 0.02, green: 0.04, blue: 0.25)
        for color in [yellow, pastelPink, navy] {
            for appearance in [ThemeAppearance.light, .dark] {
                let accent = color.readableAccent(for: appearance)
                let difference = abs(remainder(OKLab(accent).hue - OKLab(color).hue, 2 * .pi))
                XCTAssertLessThan(difference, 0.12, "\(color) \(appearance) → \(accent)")
            }
        }
    }

    func testContrastRatioMatchesWCAG() {
        XCTAssertEqual(ThemeColor(red: 0, green: 0, blue: 0).contrastRatio(with: .white), 21, accuracy: 1e-9)
        XCTAssertEqual(Self.white.contrastRatio(with: .white), 1, accuracy: 1e-9)
        // #767676, the lightest grey at 4.5:1 on white.
        let grey = ThemeColor(red: 0x76 / 255.0, green: 0x76 / 255.0, blue: 0x76 / 255.0)
        XCTAssertEqual(grey.contrastRatio(with: .white), 4.54, accuracy: 0.01)
    }
}
