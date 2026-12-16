import AVFoundation
import SwiftUI

@main
struct OpenWallpaperEngineiPadApp: App {
    @State private var library = WallpaperLibrary()

    init() {
        // Wallpaper sound mixes with other apps and follows the silent switch.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(library)
        }
    }
}
