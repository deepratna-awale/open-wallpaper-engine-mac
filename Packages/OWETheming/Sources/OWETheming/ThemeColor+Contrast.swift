import Foundation

/// Which of macOS's appearances a colour is drawn in.
public enum ThemeAppearance: Sendable {
    case light
    case dark
}

extension ThemeColor {
    /// WCAG 2's relative luminance: 0 for black, 1 for white.
    public var relativeLuminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG 2's contrast ratio with `other`: 1 (none) to 21 (black on white).
    public func contrastRatio(with other: ThemeColor) -> Double {
        let (a, b) = (relativeLuminance, other.relativeLuminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The luminances an accent of `appearance` is kept between, so text in it reads on the
    /// window and white text reads on it.
    ///
    /// - Light: at most WCAG's 4.5:1 against white, which is the lightest a window, a list or a
    ///   field is, and which white text on the accent (a prominent button, a selected row) gets
    ///   too.
    /// - Dark: at least 4.5:1 against the darkest window background (#1E1E1E), and white text on
    ///   the accent keeps 3:1, WCAG's floor for the large and bold labels of filled buttons.
    ///   macOS's own blue (#0A84FF) sits in this band.
    public static func readableLuminance(for appearance: ThemeAppearance) -> ClosedRange<Double> {
        switch appearance {
        case .light:
            return 0...(1.05 / 4.5 - 0.05)
        case .dark:
            let background = ThemeColor(red: 0x1E / 255.0, green: 0x1E / 255.0, blue: 0x1E / 255.0).relativeLuminance
            return (4.5 * (background + 0.05) - 0.05)...(1.05 / 3 - 0.05)
        }
    }

    /// This colour as an accent that reads in `appearance` (`readableLuminance(for:)`): itself
    /// when it already does; otherwise lightened or darkened in OKLab, which keeps its hue, and
    /// with its chroma eased only as far as sRGB needs.
    public func readableAccent(for appearance: ThemeAppearance) -> ThemeColor {
        let band = Self.readableLuminance(for: appearance)
        let luminance = relativeLuminance
        guard !band.contains(luminance) else { return self }
        let target = luminance < band.lowerBound ? band.lowerBound : band.upperBound
        let lab = OKLab(self)
        // Luminance rises with OKLab lightness at a fixed hue and chroma: bisect for the target,
        // landing on the readable side of it.
        var low = 0.0, high = 1.0
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if Self.inGamut(lightness: middle, chroma: lab.chroma, hue: lab.hue).relativeLuminance < target {
                low = middle
            } else {
                high = middle
            }
        }
        return Self.inGamut(lightness: luminance < band.lowerBound ? high : low, chroma: lab.chroma, hue: lab.hue)
    }

    /// The colour of `lightness` and `hue` with as much of `chroma` as sRGB holds.
    private static func inGamut(lightness: Double, chroma: Double, hue: Double) -> ThemeColor {
        var low = 0.0, high = chroma
        if OKLab(lightness: lightness, chroma: chroma, hue: hue).isInSRGBGamut {
            return OKLab(lightness: lightness, chroma: chroma, hue: hue).themeColor
        }
        for _ in 0..<30 {
            let middle = (low + high) / 2
            if OKLab(lightness: lightness, chroma: middle, hue: hue).isInSRGBGamut { low = middle } else { high = middle }
        }
        return OKLab(lightness: lightness, chroma: low, hue: hue).themeColor
    }
}
