import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func lockScreenPlayerStaysClearOfClockAndUnlockRegions() throws {
  let displays = [
    CGRect(x: 0, y: 0, width: 1_280, height: 800),
    CGRect(x: -1_920, y: 120, width: 1_920, height: 1_080),
    CGRect(x: 240, y: -680, width: 1_020, height: 600),
  ]
  for screen in displays {
    let layout = try #require(LockScreenPlayerLayout(screen: screen, wantsLyrics: true))
    #expect(screen.contains(layout.frame))
    #expect(layout.frame.minX >= screen.minX + screen.width * 0.66)
    #expect(layout.frame.minY >= screen.minY + screen.height * 0.28)
    #expect(layout.frame.maxY <= screen.maxY - screen.height * 0.29)
  }
  let shortScreen = displays[2]
  #expect(LockScreenPlayerLayout(screen: shortScreen, wantsLyrics: true)?.showsLyrics == false)
  #expect(LockScreenPlayerLayout(screen: displays[0], wantsLyrics: false)?.showsLyrics == false)
  #expect(
    LockScreenPlayerLayout(screen: .init(x: 0, y: 0, width: 720, height: 600), wantsLyrics: true)
      == nil)
}

@Test @MainActor
func lockScreenPanelCannotReceiveKeyboardFocus() {
  let panel = LockScreenPlayerPanel(frame: .init(x: 700, y: 340, width: 300, height: 142))
  defer { panel.close() }
  #expect(!panel.canBecomeKey)
  #expect(!panel.canBecomeMain)
  #expect(panel.styleMask.contains(.nonactivatingPanel))
  #expect(panel.canBecomeVisibleWithoutLogin)
  #expect(!panel.isVisible)
}

@Test @MainActor
func lockScreenPlayerPreferencesPersistAndStartWithLyricsAvailable() throws {
  let suite = "arclet-lock-player-prefs-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let first = Workspace(defaults: defaults)
  #expect(!first.showLockScreenPlayer)
  #expect(first.showLockScreenLyrics)
  first.showLockScreenPlayer = true
  first.showLockScreenLyrics = false
  let restored = Workspace(defaults: defaults)
  #expect(restored.showLockScreenPlayer)
  #expect(!restored.showLockScreenLyrics)
}

@Test @MainActor
func lockScreenPlayerRendersSharedLyricsAndCompactControls() async throws {
  let suite = "arclet-lock-player-visual-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let track = Track(
    title: "Evening Light", artist: "Studio Sessions", album: "", player: .spotify,
    playing: false, position: 10.5, duration: 130, artworkReference: "", sampledAt: Date())
  workspace.media.track = track
  workspace.media.lyricController.setAutomatic(false)
  let lrc = """
    [00:04]Through the window
    [00:10]<00:10>Evening <00:11>light<00:12>
    [00:15]Across the lake
    """
  await workspace.media.lyricController.select(track) { lrc }?.value
  guard case .synced = workspace.media.lyricController.state else {
    Issue.record("Expected the Lock Screen to use the shared synchronized lyrics")
    return
  }

  let screen = CGRect(x: 0, y: 0, width: 1_280, height: 800)
  for wantsLyrics in [true, false] {
    let layout = try #require(LockScreenPlayerLayout(screen: screen, wantsLyrics: wantsLyrics))
    let content = LockScreenPlayerView(workspace: workspace, showsLyrics: layout.showsLyrics) {
      false
    }
    .environment(\.notchSnapshot, true)
    .environment(\.notchWindowGlassEnabled, false)
    let image = try await renderNotchWidget(content, size: layout.frame.size)
    #expect(image.size == layout.frame.size)
    if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
      let png = try #require(image.representation(using: .png, properties: [:]))
      let filename = wantsLyrics ? "lock-screen-lyrics.png" : "lock-screen-compact.png"
      try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(filename))
    }
  }
}
