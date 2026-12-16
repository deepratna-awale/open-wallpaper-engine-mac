import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(WallpaperLibrary.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(PlaybackSettings.ambientAfterMinutesKey) private var ambientAfterMinutes = 0
    @AppStorage(PlaybackSettings.lastWallpaperKey) private var lastWallpaper = ""
    @State private var playing: LibraryWallpaper?
    @State private var isPickingFolders = false
    @State private var showsSettings = false
    @State private var lastInteraction = Date.now
    @State private var pendingDeletion: LibraryWallpaper?

    private let columns = [GridItem(.adaptive(minimum: 220), spacing: 20)]

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Wallpapers")
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if library.isImporting {
                            ProgressView()
                        }
                        Button {
                            isPickingFolders = true
                        } label: {
                            Label("Import Wallpapers", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            showsSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    }
                }
        }
        .background(InteractionMonitor { lastInteraction = .now })
        .fileImporter(isPresented: $isPickingFolders, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task { await library.importFolders(urls) }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
        }
        .fullScreenCover(item: $playing, onDismiss: { lastInteraction = .now }) { wallpaper in
            PlayerView(wallpaper: wallpaper)
        }
        .alert("Some folders weren't imported", isPresented: importFailed) {
            Button("OK") { library.importFailures = [] }
        } message: {
            Text("Each wallpaper folder needs its project.json: \(library.importFailures.formatted(.list(type: .and)))")
        }
        .confirmationDialog("Delete this wallpaper?", isPresented: deletionAsked, titleVisibility: .visible,
                            presenting: pendingDeletion) { wallpaper in
            Button("Delete", role: .destructive) { try? library.delete(wallpaper) }
        } message: { wallpaper in
            Text("\(wallpaper.title) is removed from this iPad.")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { library.reload() }
        }
        .task(id: ambientAfterMinutes) {
            await startAmbientModeWhenIdle()
        }
    }

    @ViewBuilder
    private var content: some View {
        if library.wallpapers.isEmpty {
            ContentUnavailableView {
                Label("No Wallpapers", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("Import Wallpaper Engine folders, or copy them into Open Wallpaper Engine in the Files app under On My iPad.")
            } actions: {
                Button("Import Wallpapers") { isPickingFolders = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(library.wallpapers) { wallpaper in
                        Button {
                            play(wallpaper)
                        } label: {
                            WallpaperTile(wallpaper: wallpaper)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                pendingDeletion = wallpaper
                            }
                        }
                    }
                }
                .padding(20)
            }
            .refreshable { library.reload() }
        }
    }

    private var importFailed: Binding<Bool> {
        Binding(get: { !library.importFailures.isEmpty }, set: { if !$0 { library.importFailures = [] } })
    }

    private var deletionAsked: Binding<Bool> {
        Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
    }

    private func play(_ wallpaper: LibraryWallpaper) {
        if wallpaper.isPlayable { lastWallpaper = wallpaper.folder.lastPathComponent }
        playing = wallpaper
    }

    /// Ambient mode: after the chosen minutes without a touch, the last wallpaper played fills
    /// the screen, as a screen saver would.
    private func startAmbientModeWhenIdle() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(10))
            guard ambientAfterMinutes > 0, playing == nil, scenePhase == .active,
                  Date.now.timeIntervalSince(lastInteraction) >= Double(ambientAfterMinutes) * 60,
                  let wallpaper = library.wallpaper(named: lastWallpaper), wallpaper.isPlayable else { continue }
            playing = wallpaper
        }
    }
}

private struct WallpaperTile: View {
    let wallpaper: LibraryWallpaper

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PreviewImage(url: wallpaper.preview)
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                    if !wallpaper.isPlayable {
                        Group {
                            if wallpaper.kind == .scene {
                                Text("Scene: coming later")
                            } else {
                                Text("Not supported")
                            }
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: .capsule)
                        .padding(8)
                    }
                }
            Text(wallpaper.title)
                .font(.headline)
                .lineLimit(1)
        }
        .contentShape(.rect)
    }
}

/// A wallpaper's preview picture (the first frame of a GIF), read off the main thread.
struct PreviewImage: View {
    let url: URL?
    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
            }
            .clipped()
            .task(id: url) {
                guard let url else { return }
                image = await Task.detached { UIImage(contentsOfFile: url.path(percentEncoded: false))?.preparingThumbnail(of: CGSize(width: 640, height: 400)) }.value
            }
    }
}
