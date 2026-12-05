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
