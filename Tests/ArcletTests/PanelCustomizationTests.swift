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
  workspace.panelCustomization.hiddenDockTabs = [.media, .tools, .settings, .home]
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
    restored.panelCustomization.dockTabs == [.home, .calendar, .focus, .shelf, .agents, .settings])
  #expect(restored.panelCustomization.compactItems == [.timer, .volume])
  #expect(restored.customAccent?.hex == "#46A7E1")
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
