//
//  AppAccentTint.swift
//  Open Wallpaper Engine
//

import AppKit
import OWEInspectorKit
import OWETheming
import SwiftUI

/// Theming's colour, made readable (`Color(readableTint:)`), as the accent of a window's SwiftUI
/// content: `.tint` (buttons, toggles, sliders, links, progress) and `appAccentColor`
/// (OWEInspectorKit), which the app's and the editor's own accent drawings use in place of
/// `Color.accentColor`. Without a tint (Theming off,
/// or Settings › Theming's "Open Wallpaper Engine" set to the system accent) both are the system
/// accent. Applied at the root of every window (`appAccentTint()`).
struct AppAccentTint: ViewModifier {
    @ObservedObject var accent: SystemAccentColor

    func body(content: Content) -> some View {
        let tint = accent.themeTint.map(Color.init(readableTint:))
        content
            .tint(tint)
            .environment(\.appAccentColor, tint ?? .accentColor)
    }
}

extension View {
    /// Gives a window's content Theming's tint; see `AppAccentTint`.
    func appAccentTint(_ accent: SystemAccentColor = .shared) -> some View {
        modifier(AppAccentTint(accent: accent))
    }
}

extension Color {
    /// Theming's tint as an accent that reads in the window's appearance
    /// (`ThemeColor.readableAccent(for:)`): text and icons in it stand out from the window, and the
    /// white label of a filled button stands out from it. A wallpaper's colour can be anything, a
    /// pale yellow or a near black, so it keeps its hue and gets only the lightness that reads.
    init(readableTint tint: ThemeColor) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let color = tint.readableAccent(for: isDark ? .dark : .light)
            return NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1)
        })
    }
}
