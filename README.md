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

