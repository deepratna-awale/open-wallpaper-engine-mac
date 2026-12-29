import Foundation

/// One CEF build the app accepts: the official "minimal" binary distribution from
/// cef-builds.spotifycdn.com for one CPU architecture, pinned by SHA-256. A new app release pins a
/// new build here; the app never installs an unpinned or "latest" build.
///
/// To pin a new build: download both minimal archives, check them against the SHA-1 in the
/// CDN's index.json, compute `shasum -a 256`, update the table, and re-vendor `Vendor/cef/include`
/// from the same archive (the helper is compiled against those headers).
struct ChromiumEnginePin: Equatable, Sendable {
    /// CEF's version string, e.g. "158.0.7+g8900448+chromium-158.0.8127.108"; also the install folder name.
    let version: String
    /// CEF's platform name: `macosarm64` or `macosx64`.
    let platform: String
    /// Lowercase hex SHA-256 of the archive.
    let sha256: String
    /// Bytes of the archive.
    let downloadSize: Int64
    /// Bytes the unpacked framework takes, for Settings before installing.
    let installedSize: Int64

    var archiveName: String { "cef_binary_\(version)_\(platform)_minimal.tar.bz2" }

    /// The archive's folder at the top of the tarball.
    var archiveRoot: String { "cef_binary_\(version)_\(platform)_minimal" }

    var downloadURL: URL {
        // `+` must be escaped in the path, as the CDN's own links do.
        let name = archiveName.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~")))!
        return URL(string: "https://cef-builds.spotifycdn.com/\(name)")!
    }

    /// The builds this app release accepts, one per architecture.
    static let pinned: [ChromiumEnginePin] = [
        ChromiumEnginePin(version: "158.0.7+g8900448+chromium-158.0.8127.108", platform: "macosarm64",
                          sha256: "45a375d112040bd5b1aa38df1dedb6152b5bc44fd5cf5ee5fca85a3050aa7647",
                          downloadSize: 140_860_980, installedSize: 362_684_416),
        ChromiumEnginePin(version: "158.0.7+g8900448+chromium-158.0.8127.108", platform: "macosx64",
                          sha256: "6f1e4bd48023e639dbdca3fa16beaffcefe2903fdace7cb45a1e5a0a7295acd8",
                          downloadSize: 149_281_486, installedSize: 383_913_984),
    ]

    /// The platform name of the architecture this process runs as.
    static var hostPlatform: String {
        #if arch(arm64)
        return "macosarm64"
        #else
        return "macosx64"
        #endif
    }

    /// The pin for this process's architecture.
    static func current(from pins: [ChromiumEnginePin] = pinned, platform: String = hostPlatform) -> ChromiumEnginePin? {
        pins.first { $0.platform == platform }
    }
}
