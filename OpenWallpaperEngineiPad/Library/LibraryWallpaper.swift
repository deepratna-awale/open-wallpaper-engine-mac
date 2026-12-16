import Foundation
import WEFormat

/// One wallpaper folder of the library, as its project.json describes it.
struct LibraryWallpaper: Identifiable, Hashable {
    enum Kind: String {
        case scene, video, web, application, unknown
    }

    let folder: URL
    let title: String
    let kind: Kind
    let file: String?
    let preview: URL?

    var id: URL { folder }

    /// The file the wallpaper plays: the video, or the web page.
    var entryURL: URL? {
        guard let file, !file.isEmpty else { return nil }
        return folder.appending(path: file)
    }

    /// Whether this app can play it yet.
    var isPlayable: Bool {
        (kind == .video || kind == .web) && entryURL != nil
    }

    init?(folder: URL) {
        guard let root = try? WEProjectFile.json(in: folder) else { return nil }
        self.folder = folder
        let title = (root["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.title = title.isEmpty ? folder.lastPathComponent : title
        kind = Kind(rawValue: ((root["type"] as? String) ?? "").lowercased()) ?? .unknown
        file = root["file"] as? String
        preview = (root["preview"] as? String).map { folder.appending(path: $0) }.flatMap {
            FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) ? $0 : nil
        }
    }
}
