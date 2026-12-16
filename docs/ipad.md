# iPad App

**Open Wallpaper Engine for iPad** (target OpenWallpaperEngineiPad, iPadOS 17 or later) plays
Wallpaper Engine's video and web wallpapers full screen. Scene wallpapers come later: the scene
engine has to move out of the Mac framework into a package that builds for iPadOS first (see
[`architecture.md`](architecture.md), "Modules").

## What iPadOS allows

- **No live Home Screen or Lock Screen wallpaper from an app.** iPadOS has no API for an app to set
  or animate the wallpaper. Only the user sets it, in Settings or on the Lock Screen
  ([Apple Developer Forums](https://developer.apple.com/forums/thread/765870)).
- **A Live Photo on the Lock Screen.** iPadOS 17 or later plays a Live Photo wallpaper's motion when
  the iPad wakes ([iPad User Guide](https://support.apple.com/guide/ipad/create-a-custom-lock-screen-ipad782d4de8/ipados)).
  The Mac app's [iPhone & iPad Export](iphone-ipad-export.md) makes those Live Photos today.
- **No screen saver.** iPadOS has no screen saver for apps to provide. The nearest is the app's
  own **ambient mode**, below.

## Using it

- **Import Wallpapers** (or **Files › On My iPad › Open Wallpaper Engine**) takes Wallpaper Engine
  wallpaper folders: each folder with its `project.json`, as in Wallpaper Engine's or the Mac app's
  library. The app copies them into its own Documents folder.
- Tap a video or web wallpaper to play it full screen. Touch the screen to show **Mute** and
  **Close**; they hide again after a few seconds.
- Touch and hold a wallpaper to delete it.

## Settings

- **Play Wallpaper Sound** (off by default): a video's sound. It mixes with other audio and is
  silenced by the Ring/Silent switch.
- **Keep Screen On While Playing** (on by default): the iPad doesn't lock while a wallpaper plays.
- **Start Ambient Mode**: when the app is open and nobody touches the screen for this long, the last
  wallpaper played fills the screen. **Never** turns it off.

## How it is built

The app is SwiftUI and UIKit and links two packages, not the Mac framework:

- `Packages/WEFormat` reads `project.json`.
- `Packages/WEPlayback` has the playback pieces shared with the Mac app: the gapless video loop
  (`GaplessLoop`) and the web wallpaper property bridge (`WebWallpaperPropertyBridge`, the
  `wallpaperPropertyListener` scripts Wallpaper Engine's web API needs).

A web wallpaper's page loads from its folder as a file URL, so pages that fetch their own files
with `XMLHttpRequest` or `fetch` may not work yet; the Mac app serves them from its own URL scheme.

CI builds the app for the iOS Simulator, unsigned. To run it on an iPad, open the project in Xcode,
choose the OpenWallpaperEngineiPad scheme and your own team under Signing & Capabilities.
