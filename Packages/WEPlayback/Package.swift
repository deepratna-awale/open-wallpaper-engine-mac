// swift-tools-version:6.0
// Playback pieces of Wallpaper Engine's video and web wallpapers that don't depend on AppKit or
// UIKit, shared by the macOS app's framework and the iPad app: the web wallpaper bridge (WE's
// property listener, audio listener and pause scripts) and the gapless video loop.
import PackageDescription

let package = Package(
    name: "WEPlayback",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "WEPlayback", targets: ["WEPlayback"]),
    ],
    dependencies: [
        .package(path: "../WEFormat"),
    ],
    targets: [
        .target(name: "WEPlayback", dependencies: ["WEFormat"]),
        .testTarget(name: "WEPlaybackTests", dependencies: ["WEPlayback"]),
    ],
    swiftLanguageModes: [.v6]
)
