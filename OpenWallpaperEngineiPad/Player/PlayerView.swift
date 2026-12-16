import SwiftUI
import UIKit

/// A wallpaper filling the screen, with the status bar and the Home indicator hidden. A touch
/// shows the controls for a few seconds.
struct PlayerView: View {
    let wallpaper: LibraryWallpaper
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(PlaybackSettings.playsSoundKey) private var playsSound = false
    @AppStorage(PlaybackSettings.keepsScreenOnKey) private var keepsScreenOn = true
    @State private var showsControls = true
    @State private var touches = 0

    var body: some View {
        ZStack {
            Color.black
            wallpaperContent
        }
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            if showsControls {
                controls
                    .padding(24)
                    .transition(.opacity)
            }
        }
        .background(InteractionMonitor { touches += 1 })
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = keepsScreenOn }
        .onChange(of: keepsScreenOn) { _, keepsOn in UIApplication.shared.isIdleTimerDisabled = keepsOn }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task(id: touches) {
            withAnimation { showsControls = true }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation { showsControls = false }
        }
    }

    @ViewBuilder
    private var wallpaperContent: some View {
        if let url = wallpaper.entryURL, wallpaper.kind == .video {
            VideoWallpaperView(url: url, playsSound: playsSound, isActive: scenePhase == .active)
        } else if let url = wallpaper.entryURL, wallpaper.kind == .web {
            WebWallpaperView(page: url, folder: wallpaper.folder, isActive: scenePhase == .active)
        } else {
            UnsupportedWallpaperView(wallpaper: wallpaper)
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if wallpaper.kind == .video {
                Button {
                    playsSound.toggle()
                } label: {
                    if playsSound {
                        Label("Mute", systemImage: "speaker.wave.2.fill")
                    } else {
                        Label("Unmute", systemImage: "speaker.slash.fill")
                    }
                }
            }
            Button {
                dismiss()
            } label: {
                Label("Close", systemImage: "xmark")
            }
        }
        .labelStyle(.iconOnly)
        .font(.title2)
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(.white)
    }
}

/// A wallpaper this app can't play yet, shown as its preview picture.
private struct UnsupportedWallpaperView: View {
    let wallpaper: LibraryWallpaper

    var body: some View {
        ZStack {
            PreviewImage(url: wallpaper.preview)
            VStack(spacing: 8) {
                Text(wallpaper.title)
                    .font(.title2.weight(.semibold))
                if wallpaper.kind == .scene {
                    Text("Scene wallpapers will play on iPad in a later version.")
                } else {
                    Text("This kind of wallpaper doesn't play on iPad.")
                }
            }
            .padding(24)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: 16))
        }
    }
}
