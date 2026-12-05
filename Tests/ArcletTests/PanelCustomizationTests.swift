import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test @MainActor
func customizationRestoresExactSizesAndRetainsThemWhenChangingPresets() throws {
  let suite = "arclet-panel-customization-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(PanelDensity.spacious.rawValue, forKey: "density")
  let workspace = Workspace(defaults: defaults)
  #expect(
    workspace.panelCustomization.dimensions.expandedSize(for: workspace.density)
      == CGSize(width: 852, height: 386))

  workspace.panelCustomization.dimensions.setCustomSize(true, startingFrom: workspace.density)
  #expect(workspace.panelCustomization.dimensions[.width] == 852)
  workspace.panelCustomization.dimensions[.width] = 973
  workspace.panelCustomization.dimensions[.height] = 419
  workspace.panelCustomization.dimensions[.padding] = 17
  workspace.panelCustomization.dimensions.setCustomSize(false, startingFrom: .standard)
  workspace.density = .standard
  workspace.panelCustomization.showsDockLabels = false
  workspace.panelCustomization.hiddenDockTabs = [.media, .tools, .home]
  workspace.panelCustomization.compactItems = [.timer, .volume]
  workspace.customAccent = BackdropRGB(hex: "#46A7E1")

  let restored = Workspace(defaults: defaults)
  #expect(
    restored.panelCustomization.dimensions.expandedSize(for: restored.density)
      == CGSize(width: 740, height: 326))
  restored.panelCustomization.dimensions.setCustomSize(true, startingFrom: restored.density)
  #expect(
    restored.panelCustomization.dimensions.expandedSize(for: restored.density)
      == CGSize(width: 973, height: 419))
  #expect(restored.panelCustomization.dimensions[.padding] == 17)
  #expect(!restored.panelCustomization.showsDockLabels)
  #expect(
    restored.panelCustomization.dockTabs == [.home, .calendar, .focus, .shelf, .agents])
  #expect(restored.panelCustomization.compactItems == [.timer, .volume])
  #expect(restored.customAccent?.hex == "#46A7E1")
}

@Test @MainActor
func legacySettingsDockTabDoesNotDiscardSavedCustomization() throws {
  let suite = "app.arclet.legacy-settings-dock.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  var previous = PanelCustomization()
  previous.dimensions.setCustomSize(true, startingFrom: .standard)
  previous.dimensions[.width] = 915
  previous.showsDockLabels = false
  previous.compactItems = [.timer]
  let encoded = try JSONEncoder().encode(previous)
  var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
  legacy["hiddenDockTabs"] = ["Settings", "Media"]
  defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: "panelCustomization")
  let restored = Workspace(defaults: defaults).panelCustomization
  #expect(restored.dimensions[.width] == 915)
  #expect(restored.hiddenDockTabs == [.media])
  #expect(!restored.showsDockLabels)
  #expect(restored.compactItems == [.timer])
}

@Test @MainActor
func customPanelFitsTheCurrentDisplayAndPreservesTheHardwareCutout() {
  var dimensions = PanelDimensions()
  dimensions.setCustomSize(true, startingFrom: .spacious)
  dimensions[.width] = 1_210
  dimensions[.height] = 610
  dimensions[.compactSideRoom] = 52
  dimensions[.compactExtension] = 8
  dimensions[.padding] = 100
  dimensions[.sectionSpacing] = 11
  let layout = PanelLayout()
  let hardware = NotchGeometry(
    screen: CGRect(x: 0, y: 0, width: 980, height: 580),
    left: CGRect(x: 0, y: 543, width: 400, height: 37),
    right: CGRect(x: 580, y: 543, width: 400, height: 37), safeTop: 37)
  layout.update(hardware, density: .spacious, dimensions: dimensions)

  #expect(layout.width == 968 && layout.height == 580)
  #expect(layout.cutoutWidth == 180 && layout.minimumCompactHeight == 37)
  #expect(layout.compactSize(showsPower: false) == CGSize(width: 284, height: 45))
  #expect(layout.compactSize(showsPower: true) == CGSize(width: 352, height: 45))
  #expect(layout.horizontalPadding == 32 && layout.contentHeight == 443)

  let external = NotchGeometry(
    screen: CGRect(x: -1_440, y: 0, width: 1_440, height: 900),
    left: nil, right: nil, safeTop: 0)
  layout.update(external, density: .spacious, dimensions: dimensions)
  #expect(layout.width == 1_210 && layout.height == 610)
  #expect(layout.minimumCompactHeight == 30 && layout.compactHeight == 38)
  let frames = external.alignedFrames(
    compact: layout.compactSize(showsPower: true),
    expanded: CGSize(width: layout.width, height: layout.height), offset: 80)
  #expect(frames.compact.midX == frames.expanded.midX)
  #expect(frames.compact.maxY == frames.expanded.maxY)
  #expect(external.screen.contains(frames.expanded))
}

@Test @MainActor
func hiddenCompactItemsYieldToTheNextEnabledActivity() throws {
  let suite = "arclet-compact-items-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let track = Track(
    title: "Song", artist: "Artist", album: "", player: .music, playing: true,
    position: 8, duration: 90, artworkReference: "", sampledAt: workspace.date)
  let power = PowerHUDState(connected: true, percent: 65, timeRemainingMinutes: nil)
  workspace.media.track = track
  workspace.powerHUD = power
  workspace.timer.start(at: workspace.date)

  #expect(workspace.compactIndicator == .power(power))
  workspace.panelCustomization.compactItems.remove(.power)
  #expect(workspace.compactPower == nil)
  #expect(workspace.compactIndicator == .timer)
  workspace.panelCustomization.compactItems.remove(.timer)
  #expect(workspace.compactIndicator == .playback(track))
  workspace.showLive = false
  #expect(workspace.compactIndicator == nil)
}

@Test @MainActor
func layoutSettingsAndAnIconsOnlyDockRenderAtTheSmallestCustomSize() async throws {
  let suite = "arclet-custom-render-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.panelCustomization.dimensions.setCustomSize(true, startingFrom: .standard)
  workspace.panelCustomization.dimensions[.width] = 700
  workspace.panelCustomization.dimensions[.height] = 320
  workspace.panelCustomization.dimensions[.sectionSpacing] = 12
  workspace.panelCustomization.showsDockLabels = false
  workspace.panelCustomization.hiddenDockTabs = [.media, .focus, .tools]
  let layout = PanelLayout()
  let geometry = NotchGeometry(
    screen: CGRect(x: 0, y: 0, width: 1_440, height: 900),
    left: CGRect(x: 0, y: 863, width: 630, height: 37),
    right: CGRect(x: 810, y: 863, width: 630, height: 37), safeTop: 37)
  layout.update(
    geometry, density: workspace.density, dimensions: workspace.panelCustomization.dimensions)
  let view = VStack(spacing: 8) {
    ScrollView {
      VStack(spacing: 2) {
        PanelLayoutSettings(workspace: workspace, layout: layout, accent: .cyan)
      }
    }
    .frame(height: layout.contentHeight)
    SectionBar(
      selected: .media, accent: .cyan, sections: workspace.panelCustomization.dockTabs,
      showsLabels: workspace.panelCustomization.showsDockLabels, select: { _ in })
  }
  .padding(12)
  .foregroundStyle(Ink.text)
  .frame(width: 530)
  .background(Ink.popover)
  .environment(\.notchWindowGlassEnabled, false)
  .environment(\.notchSnapshot, true)
  let size = CGSize(width: 530, height: layout.contentHeight + 62)
  let bitmap = try await renderNotchWidget(view, size: size)
  #expect(bitmap.size == size)
  if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
    let png = try #require(bitmap.representation(using: .png, properties: [:]))
    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("custom-layout.png"))
  }
}
