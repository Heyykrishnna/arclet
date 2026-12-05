import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test @MainActor
func settingsWindowIsSeparateAndKeepsTheActiveNotchSection() throws {
  _ = NSApplication.shared
  let suite = "app.arclet.settings-window.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.select(.shelf)
  workspace.rememberSection = true

  let controller = SettingsWindowController(
    workspace: workspace, layout: PanelLayout(), feedback: { _ in }, openFeature: { _, _ in })
  let window = try #require(controller.window)
  #expect(window.title == "Arclet Settings")
  #expect(window.styleMask.contains(.resizable))
  #expect(window.contentView != nil)
  controller.close()
  #expect(controller.window === window)
  #expect(Workspace(defaults: defaults).tab == .shelf)
  #expect(workspace.panelCustomization.dockTabs.map(\.rawValue).contains("Settings") == false)
  #expect(WorkspaceTab.keyboardShortcuts["8"] == .agents)
}

@Test @MainActor
func settingsRendersEveryCategoryAtMinimumSize() async throws {
  let suite = "app.arclet.settings-render.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.panelCustomization.dimensions.setCustomSize(true, startingFrom: .standard)
  workspace.media.runningPlayers = [.safari]
  let layout = PanelLayout()
  let minimum = CGSize(width: 690, height: 460)
  let regular = CGSize(width: 840, height: 640)
  for (size, scheme, sections) in [
    (minimum, ColorScheme.dark, SettingsSection.allCases),
    (regular, ColorScheme.light, [SettingsSection.general, .layout, .media]),
  ] {
    for section in sections {
      let content = SettingsPage(workspace: workspace, layout: layout, section: section)
        .environment(\.colorScheme, scheme)
        .environment(\.notchSnapshot, true)
        .environment(\.notchWindowGlassEnabled, false)
      let bitmap = try await renderNotchWidget(content, size: size)
      #expect(bitmap.size == size)
      if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
        let url = URL(fileURLWithPath: directory).appendingPathComponent(
          "settings-\(scheme)-\(section.id).png")
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: url)
      }
    }
  }
}

@Test @MainActor
func mediaSettingsPreserveExistingDefaultsAndControlPausedArtwork() throws {
  let suite = "app.arclet.settings-media.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let date = Date()
  let track = Track(
    title: "Nightfall", artist: "Studio A", album: "", player: .music,
    playing: false, position: 8, duration: 180, artworkReference: "", sampledAt: date)
  workspace.media.track = track
  #expect(workspace.compactArtworkTrack == track)
  #expect(workspace.showMediaOutputPicker)
  workspace.showPausedTrack = false
  workspace.showMediaOutputPicker = false
  #expect(workspace.compactArtworkTrack == nil)
  let playing = track.settingPlayback(true, at: date)
  workspace.media.track = playing
  #expect(workspace.compactArtworkTrack == playing)
  workspace.showLive = false
  #expect(workspace.compactArtworkTrack == nil)
  let restored = Workspace(defaults: defaults)
  #expect(!restored.showPausedTrack)
  #expect(!restored.showMediaOutputPicker)
}

@Test
func settingsSwitchTracksClicksDragMidpointsAndDirection() {
  #expect(SettingsSwitchDrag.selection(isOn: false, translation: .zero, rightToLeft: false) == true)
  #expect(SettingsSwitchDrag.selection(isOn: true, translation: .zero, rightToLeft: false) == false)
  #expect(
    SettingsSwitchDrag.selection(
      isOn: false, translation: CGSize(width: 8, height: 0), rightToLeft: false) == false)
  #expect(
    SettingsSwitchDrag.selection(
      isOn: false, translation: CGSize(width: 11, height: 0), rightToLeft: false) == true)
  #expect(
    SettingsSwitchDrag.selection(
      isOn: true, translation: CGSize(width: -11, height: 0), rightToLeft: false) == false)
  #expect(
    SettingsSwitchDrag.selection(
      isOn: false, translation: CGSize(width: 4, height: 20), rightToLeft: false) == nil)
  #expect(
    SettingsSwitchDrag.selection(
      isOn: false, translation: CGSize(width: -11, height: 0), rightToLeft: true) == true)
