import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PlaybackSettings.playsSoundKey) private var playsSound = false
    @AppStorage(PlaybackSettings.keepsScreenOnKey) private var keepsScreenOn = true
    @AppStorage(PlaybackSettings.ambientAfterMinutesKey) private var ambientAfterMinutes = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Play Wallpaper Sound", isOn: $playsSound)
                    Toggle("Keep Screen On While Playing", isOn: $keepsScreenOn)
                }
                Section {
                    Picker("Start Ambient Mode", selection: $ambientAfterMinutes) {
                        ForEach(PlaybackSettings.ambientChoices, id: \.self) { minutes in
                            if minutes == 0 {
                                Text("Never").tag(minutes)
                            } else {
                                Text(Duration.seconds(minutes * 60).formatted(.units(allowed: [.minutes], width: .wide)))
                                    .tag(minutes)
                            }
                        }
                    }
                } footer: {
                    Text("When the app is open and nobody touches the screen for this long, the last wallpaper you played fills the screen. iPadOS doesn't let apps set the Home Screen or Lock Screen wallpaper.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
