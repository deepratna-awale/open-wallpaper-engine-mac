import SwiftUI

/// After an update, when wallpapers an earlier version unpacked wait for their package and there is
/// no Steam login to download it with: why, and the login.
struct UnpackedWallpapersLoginView: View {
    @ObservedObject var account: SteamAccount
    let waiting: UnpackedBundleRestoreService.Waiting
    /// There is a login.
    let startDownloads: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text("Log in to Steam to download your wallpapers again")
                    .font(.title2.bold())
            } icon: {
                Image(systemName: "shippingbox")
            }
            Text("Earlier versions unpacked your Workshop scenes into loose files. This version plays a scene straight from its Workshop package, so each one is downloaded once more, then its loose files are deleted. Log in to Steam to start the downloads.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Wallpapers to download: \(waiting.count), about \(waiting.bytes.formatted(.byteCount(style: .file)))",
                 comment: "%lld is a number of wallpapers, %@ a size such as 4.2 GB")
                .font(.headline)
            SteamSignInView(account: account)
                .padding(.vertical, 6)
            HStack {
                Spacer()
                if account.isSignedIn {
                    Button("Done", action: onDismiss)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Not Now", action: onDismiss)
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(20)
        .frame(width: 520)
        .onChange(of: account.isSignedIn) { _, isSignedIn in
            if isSignedIn { startDownloads() }
        }
    }
}

