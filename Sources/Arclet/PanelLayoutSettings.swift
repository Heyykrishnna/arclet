import SwiftUI

struct PanelLayoutSettings: View {
  @Bindable var workspace: Workspace
  let layout: PanelLayout
  let accent: Color

  var body: some View {
    Group {
      SettingsRow("Panel size") {
        GlassSegments(
          title: "Panel size", choices: SizeChoice.allCases,
          selection: Binding(get: { sizeChoice }, set: chooseSize)
        ) { $0.rawValue }
        .frame(width: 190)
      }
      if workspace.panelCustomization.dimensions.customSize {
        dimension(.width, title: "Expanded width", icon: "arrow.left.and.right")
        dimension(.height, title: "Expanded height", icon: "arrow.up.and.down")
      }
      SettingsRow("Expanded on this display") {
        Text("\(Int(layout.width)) × \(Int(layout.height)) pt")
          .font(.system(size: 11, design: .monospaced))
          .foregroundStyle(Ink.secondary)
      }
      divider
      dimension(
        .compactSideRoom, title: "Compact width", icon: "arrow.left.and.right",
        baseline: layout.hardware ? layout.cutoutWidth : 74, multiplier: 2)
      dimension(
        .compactExtension, title: "Compact height", icon: "arrow.up.and.down",
        baseline: layout.minimumCompactHeight)
      dimension(.padding, title: "Side padding", icon: "rectangle.inset.filled")
      dimension(.sectionSpacing, title: "Vertical spacing", icon: "arrow.up.and.down")

      SettingsRow("Display") {
        GlassMenu(
          title: "Display",
          value: workspace.screenChoices.first { $0.id == workspace.displayID }?.name
            ?? "Automatic",
          width: 148,
          choices: [
            GlassChoice(title: "Automatic", selected: workspace.displayID == 0) {
              workspace.displayID = 0
            }
          ]
            + workspace.screenChoices.map { screen in
              GlassChoice(
                title: screen.name, key: "display-\(screen.id)",
                selected: screen.id == workspace.displayID
              ) { workspace.displayID = screen.id }
            }
        )
      }
      if !layout.hardware {
        DimensionSetting(
          title: "Horizontal alignment", icon: "arrow.left.and.right",
          value: $workspace.horizontalOffset, range: -80...80, accent: accent,
          report: workspace.announce, appliesDuringDrag: true)
      }
      HStack {
        Spacer()
        ActionButton(title: "Reset dimensions", icon: "arrow.counterclockwise") {
          workspace.panelCustomization.dimensions = PanelDimensions()
          workspace.density = .standard
          workspace.horizontalOffset = 0
        }
      }
      divider
      SettingsRow("Show dock labels") {
        GlassToggle(title: "Show dock labels", isOn: $workspace.panelCustomization.showsDockLabels)
      }
      ForEach(WorkspaceTab.allCases.filter { $0 != .home && $0 != .settings }) { tab in
        SettingsRow("Show \(tab.rawValue) in dock") {
          GlassToggle(
            title: "Show \(tab.rawValue) in dock",
            isOn: Binding(
              get: { !workspace.panelCustomization.hiddenDockTabs.contains(tab) },
              set: { visible in
                if visible {
                  workspace.panelCustomization.hiddenDockTabs.remove(tab)
                } else {
                  workspace.panelCustomization.hiddenDockTabs.insert(tab)
                }
              }
            )
          )
