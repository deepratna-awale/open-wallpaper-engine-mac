/// The app's settings, kept with `@AppStorage` under these keys.
enum PlaybackSettings {
    static let playsSoundKey = "playsSound"
    static let keepsScreenOnKey = "keepsScreenOn"
    static let ambientAfterMinutesKey = "ambientAfterMinutes"
    static let lastWallpaperKey = "lastWallpaper"

    /// The idle times ambient mode can start after, in minutes; 0 is off.
    static let ambientChoices = [0, 1, 2, 5, 10, 15, 30]
}
