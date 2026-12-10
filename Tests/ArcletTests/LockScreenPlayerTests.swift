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
