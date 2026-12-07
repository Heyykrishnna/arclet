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
  #expect(SettingsSwitchDrag.position(isOn: true, horizontal: 100, rightToLeft: false) == 1)
  #expect(SettingsSwitchDrag.position(isOn: false, horizontal: -100, rightToLeft: false) == 0)
}

@Test @MainActor
func settingsSwitchRendersOnOffAndDisabledStates() async throws {
  let size = CGSize(width: 220, height: 52)

  func render(_ isOn: Bool, enabled: Bool) async throws -> Data {
    let content = SettingsToggle(title: "Preference", isOn: .constant(isOn))
      .disabled(!enabled)
      .frame(width: size.width, height: size.height)
      .foregroundStyle(Ink.text)
      .environment(\.colorScheme, .light)
      .environment(\.notchSnapshot, true)
      .background(Ink.popover)
    let bitmap = try await renderNotchWidget(content, size: size)
    return try #require(bitmap.representation(using: .png, properties: [:]))
  }

  let off = try await render(false, enabled: true)
  let on = try await render(true, enabled: true)
  let disabled = try await render(true, enabled: false)
  #expect(off != on)
  #expect(on != disabled)
}

@Test @MainActor
func mediaSourceBrandingLoadsWithoutLaunchingEitherPlayer() throws {
  let spotify = try #require(MediaSourceBranding.spotifyMark)
  #expect(spotify.isValid)
  #expect(spotify.size.width >= 22)
  #expect(abs(spotify.size.width - spotify.size.height) <= 1)
  let music = try #require(MediaSourceBranding.musicIcon)
  #expect(music.isValid)
  #expect(music.size.width >= 30)
}

@Test
func settingsSidebarScrubUsesVisibleRowCentersAcrossGroupSpacing() {
  let track = SettingsSidebarTrack(rows: [
    .general: CGRect(x: 0, y: 20, width: 180, height: 34),
    .motion: CGRect(x: 0, y: 56, width: 180, height: 34),
    .media: CGRect(x: 0, y: 132, width: 180, height: 34),
  ])

  #expect(track.center(at: -20) == 37)
  #expect(track.center(at: 300) == 149)
  #expect(track.center(at: 118) == 118)
  #expect(track.section(at: 104) == .motion)
  #expect(track.section(at: 118) == .media)
  #expect(track.section(at: .nan) == nil)
  #expect(SettingsSidebarTrack(rows: [:]).section(at: 80) == nil)
}

@Test @MainActor
func settingsQuitActionRendersCleanlyAndInvokesTerminationHandler() async throws {
  let suite = "app.arclet.settings-quit.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  var terminated = false
  let controller = SettingsWindowController(
    workspace: workspace, layout: PanelLayout(), feedback: { _ in }, openFeature: { _, _ in },
    quit: { terminated = true })
  #expect(controller.window?.contentView != nil)
  let page = SettingsPage(workspace: workspace, layout: PanelLayout(), quit: { terminated = true })
  let bitmap = try await renderNotchWidget(
    page
      .environment(\.colorScheme, .dark)
      .environment(\.notchSnapshot, true)
      .environment(\.notchWindowGlassEnabled, false),
    size: CGSize(width: 690, height: 460))
  #expect(bitmap.size == CGSize(width: 690, height: 460))
  page.quit()
  #expect(terminated)
}
