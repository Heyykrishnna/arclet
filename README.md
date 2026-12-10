# Arclet

Arclet is a native macOS utility that turns the space around the MacBook camera notch into an interactive **Liquid Glass** workspace. It runs on Apple silicon Macs with macOS 14 or later and automatically adapts with a virtual notch on external or non-notched displays.

---

## Requirements

- **Mac:** Apple silicon (`arm64`) running **macOS 14.0 or later** (macOS 26+ enables system `.glassEffect` alongside Metal optical glass).
- **Toolchain (when building from source):** Xcode or Apple Command Line Tools with Swift 6.2 or later and the macOS 26 SDK or later. Arclet has zero external Swift package dependencies. [Xcode 26 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-26-release-notes)

---

## Download and install

### Install a prebuilt app

1. Download [Arclet for Apple silicon](https://github.com/Heyykrishnna/arclet/releases/latest/download/Arclet-macOS-arm64.dmg) from [GitHub Releases](https://github.com/Heyykrishnna/arclet/releases). You need macOS 14 or later.
2. Open **Arclet-macOS-arm64.dmg**, drag **Arclet.app** onto **Applications**, then eject the disk image. If you already use Arclet, quit it from the menu bar before replacing it.
3. Open **Arclet** from Applications. Look for its menu bar icon or press **⇧⌥Space** to open the notch. If macOS blocks the first launch, see the first-launch instructions below.

### Build from Git or a source ZIP

For Git, clone the repository and enter its directory.

```zsh
git clone https://github.com/Heyykrishnna/arclet.git
cd arclet
```

For a source ZIP, choose **Code → Download ZIP** on the [repository page](https://github.com/Heyykrishnna/arclet). Extract the archive and open Terminal in the folder that contains `Package.swift` and `scripts/`.

```zsh
./scripts/build-app.zsh
codesign --verify --strict --verbose=2 dist/Arclet.app
open dist
```

The build script compiles the release executable, generates the icon, bundles resources, and signs the app. From the Finder window, drag **Arclet.app** into **Applications**. To verify the build before moving it, run `open dist/Arclet.app`.

### Installation troubleshooting

| Symptom                                                                            | What to do                                                                                                                                                                                                                                                                                                             |
| ---------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The ZIP only contains files such as `Package.swift`, `Sources/`, and `scripts/`.   | Use **Arclet-macOS-arm64.dmg** in the release assets for the prebuilt app, or build the source using the steps above.                                                                                                                                                                                                                                 |
| The disk image fails to mount or the download is incomplete.                   | Download the DMG again. For an integrity check, download the matching `.sha256` file and run `shasum -a 256 -c Arclet-macOS-arm64.dmg.sha256` from the download folder.                                                                                                             |
| Terminal reports `invalid active developer path`, or `swift` is missing.           | Run `xcode-select --install` and finish the installer. Check `xcode-select -p` and `swift --version`. If you use full Xcode, select it in **Xcode → Settings → Locations → Command Line Tools**. [Apple's command-line tools guide](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools) |
| The build cannot find `glassEffect` or `GlassEffectContainer`.                     | Run `xcrun --sdk macosx --show-sdk-version` to check the active SDK. Select tools with the macOS 26 SDK or later. If your Mac can run Arclet but cannot run those tools, use a prebuilt app or build on a Mac with a compatible toolchain.                                                                             |
| `./scripts/build-app.zsh` reports `Permission denied` after extracting the source. | From the project root, run `zsh scripts/build-app.zsh`. If the shell reports that the script is missing, open the extracted repository folder first.                                                                                                                                                                   |
| Finder asks for administrator credentials to copy to **Applications**.             | Use an **Applications** folder inside your home folder (`~/Applications`). The Claude Code integration expects `/Applications/Arclet.app`.                                                                                                                                                                             |
| macOS cannot verify a local or trusted build.                                      | The GitHub build is signed ad hoc. After downloading from the official release, try to open Arclet once, then use **System Settings → Privacy & Security → Open Anyway** if macOS blocks it. [Apple's Gatekeeper instructions](https://support.apple.com/en-us/102445)                                                                                                   |
| macOS says Arclet is damaged, or `codesign --verify` reports a failure.            | Download the DMG again or rebuild from a clean source copy. Verify the installed app with `codesign --verify --strict /Applications/Arclet.app` before trying to open it again.                                                                                                                                          |
| Arclet launched but no window appeared.                                            | Arclet opens as a menu bar utility. Click its menu bar icon or press **⇧⌥Space**. On an external display, look for the virtual notch at the top edge.                                                                                                                                                                  |
| Media controls or the calendar are unavailable after installation.                 | In **System Settings → Privacy & Security**, check **Automation** for Arclet's access to your player and **Calendars** for Agenda.                                                                                                                                                                                     |
| Arclet shows **Browser setup** for Chrome.                                         | In Chrome, choose **View → Developer → Allow JavaScript from Apple Events**. Return to Arclet and click **Check again**. Apple Music uses macOS Automation permission. [Chromium's AppleScript guide](https://chromium.googlesource.com/experimental/website/+/HEAD/site/developers/applescript.md)                    |

### Package a build for sharing

Build a drag-to-Applications disk image and SHA-256 file on an Apple silicon Mac.

```zsh
./scripts/build-dmg.zsh
```

The script writes `dist/Arclet-macOS-arm64.dmg` and its matching `.sha256` file. For Gatekeeper to verify a public build automatically, use Developer ID signing and Apple notarization. [Apple’s distribution guidance](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)

---

## Open & Use Arclet

1. Move the pointer onto the notch, pull down on the notch pill, click it, or press **`⇧⌥Space` (Shift–Option–Space)**. The Arclet menu bar icon also opens the dashboard and settings.
2. The notch expands along a damped spring curve with configurable motion profiles and spring friction before panel content fades in, then reverses smoothly on collapse.
3. By default, Arclet uses **Liquid Glass**, syncing live with your macOS Light/Dark appearance using behind-window desktop translucency (`NSVisualEffectView`), macOS 26 `.glassEffect` (where available), and a Metal optical shader for bevel refraction, RGB chromatic dispersion, Schlick Fresnel grazing sheen, Blinn-Phong specular highlights, and layered shadows. You can also switch to **Black**, **Coast**, **Solid color**, or **Photo** in **Settings → Appearance**.
4. Move the pointer away to collapse after a brief grace period. If you open Arclet from the menu bar or with the shortcut, the grace period starts after the pointer first visits and leaves the panel. You can also drag the bottom grabber up, click **Close**, or press **Escape** when focused.
5. Arclet enforces one active instance per user session. Launching a newer build cleanly replaces an earlier running instance.

### Keyboard Shortcuts & Gestures

- **`⇧⌥Space`** — Toggle open/close from anywhere.
- **`⌘1` – `⌘6`** — Open **Home**, **Media**, **Agenda**, **Focus**, **Shelf**, or **Tools**. **`⌘8`** opens **Agents**.
- **`⌘,`** — Open the Settings window while Arclet is focused. **`⌘7`** also opens it from the notch.
- **`Space`** — Pause or resume media when the panel is focused outside text inputs. The playback button and timeline respond as soon as Arclet receives your input.
- **Drag down on notch / Drag bottom grabber up** — Interactive rubber-band open/close gestures with haptic feedback on Force Touch trackpads.

---

## What it includes

Click or drag across the bottom dock to change sections. A short underline marks keyboard focus. Use the left and right arrow keys to move between sections. [Liquid Glass tabs reference](https://liquidglass.onemorethink.dev/docs/tabs/)

- **Home** shows live CPU and memory (continuously tracked in the background even when the notch is collapsed, keeping a rolling one-minute history), the current track, the focus timer, the next Calendar event with one-click meeting join, battery status (plus animated charger connect/disconnect HUD pills with live battery percentage), and quick links to Shelf, Notes, Prompter, Mirror, and Clipboard. The music card shows the artwork, track title, and artist with a shadow tinted by the artwork. Click the card to open Media.
- **Media** controls Apple Music, Spotify, local media players (QuickTime Player, Apple TV, VLC, IINA, PotPlayerX, Infuse, Elmedia Player, mpv), and supported browsers (including local `file://` video/audio files). Pick a player to control it even when another player is active, or choose **Automatic** to let Arclet follow playback. Switch macOS audio outputs, open **Mixer** to adjust apps independently, extract real artwork/thumbnails for local files, use 10-second skips, and view lyrics from LRCLIB, Apple Music, or custom .lrc imports. Drag the playback scrubber to preview lyrics, then release to seek. The system volume slider in **Mixer** adjusts the output as you drag. With the playback scrubber focused, use the arrow keys to seek in five-second steps. The waveform moves during playback and settles on pause. Enable **Settings → Media → Audio-reactive waveform** to have the bars respond to audio levels.
- **Agenda** reads macOS Calendar (with permission), lets you browse any day, and provides one-click **Join** links for Google Meet, Zoom, Microsoft Teams, Webex, and Whereby. An upcoming timed event drops a short reminder below the notch within **five minutes** of its start. The compact notch keeps a live countdown such as **52s** in the final minute.
- **Focus** shows a countdown above a labelled ruler. Drag or flick it to adjust the duration and settle on a 15-second step. Use the arrow keys for 15-second adjustments or the buttons for one-minute adjustments. Focus also includes presets and automatic break chaining. In **Stopwatch**, drag **Slide to stop** to the end or focus it and press **Return**. **Resume** continues with the saved time and laps. Click a task or its glass checkbox to mark it done. [Time scrubber reference](https://bencho.dev/blocks/time-scrubber)
- **Shelf** opens automatically when dragging files toward the notch. Drop into **Store** for Quick Look previews, sizes, clipboard copy, Finder reveal, AirDrop share, and drag-out; or drop into **Convert** to convert images (`PNG`, `JPEG`, `HEIC`, `PDF`), video (`MP4`, `M4A`), audio (`M4A`), plain text (`PDF`), or selectable PDFs (`TXT`) without modifying originals.
- **Tools** includes persistent Notes, a square Camera Mirror with live on-device face-aligned classic filters (`Wayfarer`, `Aviator`, `Round`, `Visor`, `Halo`), aesthetic mood styles (`Studio`, `Golden`, `Fuji`, `Dreamy`, `Noir`, `Nordic`, `Neon`), and intensity/warmth/glow controls, an interactive **Teleprompter** with multi-script storage, auto-scroll, and live on-device voice word-tracking with audio-level visualizer, a searchable/pinnable Clipboard History with hex color swatches and links, a native Eyedropper (`HEX`, `RGB`, `HSL`, `SwiftUI`), an Apple Shortcuts runner, and system sound and display brightness controls.
- **Agents** displays live local and account usage for **Codex** and **Claude** (⌘8). Switch between a bar and dots, or hover over and select **Used** and **Available** on the 5-hour and Weekly plan limit meters alongside live reset countdowns. Connect your Claude account directly in Arclet without requiring Claude Code. [Context meter reference](https://bencho.dev/blocks/context-meter)
- **Settings** opens in its own window from the menu bar or the gear in the notch header. Use the sidebar for **General**, **Appearance**, **Notch & Display**, **Dock**, **Motion**, **Media**, **Live Activities**, **Focus**, and **Tools & Privacy**. Settings update the same Arclet workspace and saved preferences used by the notch. Click a sidebar category or drag the highlight to slide between sections. Click a switch, drag its thumb, or use the keyboard while it is focused. Section changes and switch detents use trackpad feedback when enabled. Arclet’s native switch uses the interaction of [DevClub UI’s Mac Switch](https://ui.devclubxnst.com/components/mac-switch) as a reference.

---

## Customize the notch

- In **Settings → Notch & Display**, choose **Compact** (740 × 326 pt), **Spacious** (852 × 386 pt), or **Custom** for independent width and height. Drag a slider and release to resize, or type an exact size in points and press Return. Arclet remembers your custom dimensions when you switch presets and fits the panel to the selected display.
- Set the compact notch’s width and height, the expanded panel’s side padding and vertical spacing, and the horizontal position on displays without a cutout. Compact height starts at the display’s minimum. **Reset dimensions** restores the default sizes, spacing, and alignment.
- The dock expands the selected icon to show its name. Click, drag, or use the arrow keys to switch sections. In **Settings → Dock**, you can hide the selected label or individual tabs. Home stays in the dock, and keyboard shortcuts still open hidden tabs.
- In **Appearance**, enter a six-digit hex accent or select a preset. In **Live Activities**, choose which activities appear in the compact notch. The display, size, and activity preferences are saved on this Mac. Media Settings includes the official icons for offline display. [Apple Music](https://apps.apple.com/us/app/apple-music/id1108187390), [Spotify](https://developer.spotify.com/documentation/design#using-our-logo).

---

## Notch widgets

- **Low battery** shows a notch alert with the current charge when the Mac reaches 15%, 10%, or 5% on battery power. The alert clears when you plug in, and a warned threshold rearms after the battery charges two percentage points above it.
- The **Home** monitor shows CPU and memory in separate rows and reads both from macOS once a second while Arclet runs (including in the background when the notch is collapsed). Each graph covers the last minute. CPU shows the share of time all cores spent working. Memory in use includes wired and compressed memory and excludes reclaimable caches. Gaps indicate unavailable samples.
- **Media** identifies available Bluetooth audio outputs and shows the selected device in its output picker. When the Mac switches to or from Bluetooth audio, the compact notch shows the new route.
- **Controls** in the panel header and **Tools** adjusts the active sound output and the selected display’s brightness when supported. Changes from macOS also update the sliders and show a brief level bar in the compact notch. Displays without native brightness support and audio devices that manage their own volume show an unavailable state. Click a compact reminder or level bar to open its section.
- In **Settings → Live Activities**, you can toggle the reminder, Bluetooth notice, sound bar, brightness bar, and other compact activities independently. In **Settings → Media**, choose the active player, whether paused artwork stays in the notch, and whether the expanded player shows the output picker.

---

## Adjust each app’s volume

Open **Media → Mixer** to see the current system output and apps that are producing sound. Drag an app’s slider, or focus it and use the arrow keys. The speaker button toggles mute, and **Reset all app volumes** restores the apps’ original output. Browser tabs share their browser’s row.

Per-app volume uses Core Audio on macOS 15 and later. The first adjustment may prompt for **System Settings → Privacy & Security → Screen & System Audio Recording**. Arclet verifies the audio path before taking over an app’s output. Levels apply during the Arclet session. The mixer releases the route when you return to 100%, and supported apps reconnect when the default output changes. An output that Arclet cannot route safely leaves the app’s original audio playing. [Apple’s Core Audio process taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps)

---

## Follow lyrics in Media

Media opens as a narrower player at the same height as the other sections. Click the quote bubble beside the track name for side-by-side lyrics. Use the expand button in the lyrics toolbar to fill the panel, then press Escape to step back through the views.

- Arclet centers and highlights the current line using the active player's playback clock. Enhanced `.lrc` files progressively reveal words or syllables when the file includes their timestamps. Line-timed sources highlight the whole line.
- Click a timestamped line to jump to it. Toggle **Follow playback** to browse other verses, then use it again to return to the current line. Scrolling also pauses follow on macOS 15 and later.
- Use **Find lyrics now** to retry a lookup, or **Import LRC lyrics** to load your own file. Plain lyrics remain selectable, and Arclet displays readable lyrics when a browser does not provide a playback clock.
- The compact notch shows the current line when timed lyrics are available. Click it to open lyrics in Media, or turn off the preview in **Settings → Media → Lyrics**.

## Open the Floating Player

Choose **Floating Player** from the Arclet menu bar item or use the floating window button in **Media**. Drag the player by its header. Click its quote bubble to expand synchronized lyrics. The player remembers that view when you hide and reopen it during the same session. Its controls and scrubber use the source selected in the notch. The player uses native Liquid Glass on macOS 26 and later, with frosted material on older versions and an opaque surface when Reduce Transparency or Increase Contrast is enabled. The floating window is available while the Mac is unlocked.

## Control playback on the Lock Screen

Turn on **Show Lock Screen player** in **Settings → Media → Lock Screen**. Play a track in connected Apple Music or Spotify and lock your Mac. Arclet shows the artwork, playback controls and timed lyrics on the right side of the primary display. Click a timed line to seek. Turn off **Show lyrics on the Lock Screen** for a shorter player.

The player appears in a locked, signed-in session and leaves the unlock controls available. Arclet uses the existing media connection and native glass appearance. Lock Screen placement uses macOS’s private WindowServer API, as documented by [SkyLightWindow](https://github.com/Lakr233/SkyLightWindow). Availability can change after a macOS update.

---

## Connect agent usage

Open **Agents** (`⌘8`) from the bottom dock:

- **Codex:** Reads recent local session counters and read-only account queries from the installed Codex app-server using your existing CLI sign-in.
- **Claude:** Click **Connect Claude** to sign in to your Claude account directly inside Arclet and sync live 5-hour and weekly usage limits alongside reset countdowns. Arclet also reads local Claude Code snapshots and sessions when available, keeping only model, token, rate-limit, and timestamp counters in `~/Library/Application Support/Arclet/AgentUsage/Claude.json`.

---

## Data and permissions

Notes, scripts, tasks, shelf references, and preferences persist locally via `UserDefaults` and `~/Library/Application Support/Arclet/`:

- **Automation:** Controls Apple Music, Spotify, and supported browsers for media playback & site favicons.
- **Calendar:** Reads events for Agenda and the 60-second pre-meeting countdown.
- **Audio Capture:** Lets the optional waveform respond to playback on macOS 14.2+. On macOS 15+, the Mixer uses it for apps you adjust. The mixer applies gain in memory, and audio is never saved.
- **Camera:** Active only while the Mirror tool is open.
- **Microphone & Speech Recognition:** Active only while Voice-follow mode is running in the Teleprompter.
- **Local Assets:** Imported background photos live at `~/Library/Application Support/Arclet/Background.jpg`; imported lyrics live at `~/Library/Application Support/Arclet/Lyrics`. Automatic lyrics query [LRCLIB](https://lrclib.net/docs) by track metadata unless disabled in Settings. Clipboard capture is opt-in, session-only in memory, and filters concealed/transient items.

---

## Build and check

Run formatting, plist validation, Swift 6 strict compilation, and the full test suite before packaging:

```zsh
./scripts/check.zsh
./scripts/build-app.zsh
codesign --verify --strict --verbose=2 dist/Arclet.app
open dist/Arclet.app
```

`scripts/build-app.zsh` supports `ARCLET_SIGN_IDENTITY` to sign with a local Apple Development or Developer ID certificate instead of ad-hoc signing (`-`). The test suite covers notch geometry, hover entry/exit, spring physics and friction, Metal Liquid Glass optics & system theme syncing, browser media parsing & favicons, 60-second calendar countdowns, battery transition HUDs, haptic routing, single-instance locking, timer persistence, lyrics matching, file conversion, agent usage readers, and off-screen Light/Dark snapshot rendering across panel densities.
