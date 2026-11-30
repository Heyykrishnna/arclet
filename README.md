# Arclet

Arclet is a native macOS utility that turns the space around the camera notch into a workspace. The packaged release is for Apple silicon Macs running macOS 14 or later. A display without a hardware cutout gets a virtual notch.

## Open Arclet

1. Extract the ZIP and move **Arclet.app** into **Applications**.
2. Open Arclet. Move the pointer onto the notch, click it, or press **Shift–Option–Space**. The Arclet menu bar icon also opens the dashboard and settings.
3. The notch widens before the panel content fades in and reverses along the same damped spring path. The panel starts with a pure black background. Move the pointer away to close the panel after a short grace period. Use the pin button to hold the workspace open. Click the close button or press **Escape** when the panel has keyboard focus.

Arclet allows one notch per user session. When a newer copy starts, it asks earlier Arclet builds to quit before showing its own notch.

This local build uses an ad-hoc signature. If Gatekeeper blocks it, use **System Settings → Privacy & Security → Open Anyway** once for Arclet. A Developer ID signature and notarization are required for standard public distribution.

## What it includes

- **Home** shows playback, the focus timer, the next Calendar event, battery status, and shortcuts to frequently used tools. The playback card takes its accent and shadow colors from the current album artwork.
- **Media** controls Apple Music and Spotify after you connect the player and allow Automation. Choose a macOS sound output and see line-synced lyrics when the current track matches the LRCLIB catalog. Arclet can also show text lyrics stored locally by Apple Music. Import a timestamped `.lrc` file to override automatic results for a track. Click any synced line to seek to it, or pause following to browse other lines. The active line is emphasized as the lyrics scroll. Drag the glass playback thumb, or focus it and use the arrow keys to seek in five-second steps.
- **Agenda** reads the system calendar after you grant permission. Browse any day and use **Join** to open links from Google Meet, Zoom, Microsoft Teams, Webex, and Whereby.
- **Focus** shows a dot-matrix countdown and an adjustment ruler on an amber glass card. It has configurable focus, short-break, and long-break timers plus a saved to-do list. Drag the ruler or use its arrow keys to adjust the remaining time in 15-second steps. The plus and minus buttons change it by one minute. Adjustments work while the timer runs and include a haptic tick on supported trackpads when enabled. Active timers use an absolute deadline so pausing, sleeping, and relaunching preserve the correct countdown.
- **Shelf** opens when a file drag reaches the notch. The green Store target keeps files or folders. The blue Convert target selects one supported file and offers output formats. Drag items out again or open their menu to reveal, share via AirDrop, convert, or remove an item. Shelf entries reference the originals. Conversion supports common images to PNG, JPEG, HEIC, or PDF, video to MP4 or M4A, audio to M4A, plain text to PDF, and selectable PDF text to TXT.
- **Tools** includes saved notes, a camera mirror, a teleprompter with timed reading and on-device voice follow, optional clipboard history, and a launcher for Apple Shortcuts by name.
- **Settings** lets you choose Black, Coast, Solid color, or Photo for the background. It also controls the display, panel size, glass finish, neutral accent, opening gesture, compact activity indicators, reduced motion, trackpad haptics, launch at login, and timer lengths. Solid color accepts a six-digit hex value. Use the footer buttons or drag the sliding selection to switch sections. The expanded panel is 740 × 310 points in Standard and 852 × 345 points in Spacious, scaled to fit the selected display. On supported Force Touch trackpads, opening, closing, switching tabs, activating controls, and entering a drop target provide haptic feedback. Section content crossfades in place. Reduce Motion switches sections instantly. macOS 26 and later use native Liquid Glass on action controls, with a material fallback for earlier versions. Arclet detects the hardware cutout and centers on it. Virtual notch positioning can be adjusted independently.

## Data and permissions

Notes, scripts, tasks, shelf references, and preferences are stored locally in macOS preferences. When Audio-reactive waveform is enabled on macOS 14.2 or later, Arclet asks for system audio permission and uses live levels from the selected player only while the compact waveform is visible. It does not save audio. The indicator uses playback timing when audio levels are unavailable. An imported background photo is resized and stored locally at `~/Library/Application Support/Arclet/Background.jpg`. Imported lyrics are stored in `~/Library/Application Support/Arclet/Lyrics`. Automatic lyrics looks up the current track’s title, artist, album, and duration with [LRCLIB](https://lrclib.net/docs). You can turn it off in Settings. Catalog lyrics are kept in a small in-memory cache for the current session. Clipboard history is opt-in, stores text in memory for the current session, and excludes items marked concealed, transient, or autogenerated by their source application. The camera and microphone stop when their tool is left or the panel closes. Voice follow requires an available on-device recognizer for the current language. Spotify sends artwork URLs through its desktop player, and Arclet downloads the artwork from Spotify's image service.

## Build and check

Use Xcode or the Apple Command Line Tools with a recent macOS SDK and Swift 6. The project has no external package dependencies.

```sh
./scripts/check.zsh
./scripts/build-app.zsh
codesign --verify --strict --verbose=2 dist/Arclet.app
open dist/Arclet.app
```

The build script compiles the executable, generates the app icon, bundles the generated coastal image, assembles the app bundle, and verifies its signature. Set `ARCLET_SIGN_IDENTITY` to use a local signing identity.

The test suite covers notch geometry, hover entry and exit, spring timing and morphing, haptic event routing, single-instance ownership, slider scaling, file-drop routing, backdrop selection and photo import, timer state, lyrics parsing and catalog matching, retry handling, script matching, meeting URLs, local persistence, conversion, and off-screen rendering at both panel sizes. The release was built on Apple silicon. Live camera, microphone, Calendar, music playback, and AirDrop use macOS permissions or external apps and devices.
