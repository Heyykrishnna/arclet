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
        }
      }
    }
  }

  private enum SizeChoice: String, CaseIterable {
    case compact = "Compact"
    case spacious = "Spacious"
    case custom = "Custom"
  }

  private var sizeChoice: SizeChoice {
    if workspace.panelCustomization.dimensions.customSize { return .custom }
    return workspace.density == .standard ? .compact : .spacious
  }

  private func chooseSize(_ choice: SizeChoice) {
    switch choice {
    case .compact: workspace.density = .standard
    case .spacious: workspace.density = .spacious
    case .custom: break
    }
    workspace.panelCustomization.dimensions.setCustomSize(
      choice == .custom, startingFrom: workspace.density)
  }

  private var divider: some View {
    Rectangle().fill(Ink.line).frame(height: 1).padding(.vertical, 4)
  }

  private func dimension(
    _ metric: PanelDimensions.Metric, title: String, icon: String, baseline: Double = 0,
    multiplier: Double = 1
  ) -> some View {
    DimensionSetting(
      title: title, icon: icon,
      value: Binding(
        get: { baseline + workspace.panelCustomization.dimensions[metric] * multiplier },
        set: { workspace.panelCustomization.dimensions[metric] = ($0 - baseline) / multiplier }
      ),
      range: (baseline + metric.range.lowerBound * multiplier)...(baseline + metric.range.upperBound
        * multiplier),
      accent: accent, report: workspace.announce)
  }
}

private struct DimensionSetting: View {
  let title: String
  let icon: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  var step: Double = 1
  let accent: Color
  let report: (String) -> Void
  var appliesDuringDrag = false
  @ViewState private var text = ""

  var body: some View {
    SettingsRow(title) {
      LiquidSlider(
        title: title, value: $value, range: range, step: step, increment: step, accent: accent,
        height: 25, appliesDuringDrag: appliesDuringDrag
      )
      .frame(width: 124)
      GlassField(title: "\(title) in points", icon: icon, text: $text, submit: apply)
        .frame(width: 82)
      GlyphButton(icon: "checkmark", title: "Apply \(title.lowercased())", size: 21, action: apply)
        .disabled(text == formatted(value))
    }
    .help("\(formatted(range.lowerBound)) to \(formatted(range.upperBound)) points")
    .onChange(of: value, initial: true) { _, current in text = formatted(current) }
  }

  private func formatted(_ number: Double) -> String { String(Int(number.rounded())) }

  private func apply() {
    let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let number = Double(input), number.isFinite, range.contains(number) else {
      report(
        "Enter \(formatted(range.lowerBound)) to \(formatted(range.upperBound)) points for \(title.lowercased())."
      )
      return
    }
    value = SliderScale(range: range, step: step).quantized(number)
    text = formatted(value)
  }
}
