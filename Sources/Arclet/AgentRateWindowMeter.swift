import SwiftUI

private enum UsageDisplay: String {
  case bar, dots

  var alternate: Self { self == .bar ? .dots : .bar }
  var icon: String { self == .bar ? "chart.bar.xaxis" : "circle.grid.3x3.fill" }
}

private enum UsageSegment: String, CaseIterable, Identifiable {
  case used = "Used"
  case available = "Available"

  var id: Self { self }
}

struct AgentRateWindowMeter: View {
  let window: AgentRateWindow
  let now: Date
  let tint: Color
  @AppStorage("agentContextDisplay") private var display = UsageDisplay.bar
  @ViewState private var selected: UsageSegment?
  @ViewState private var legendHover: UsageSegment?
  @ViewState private var meterHover: UsageSegment?
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.colorScheme) private var colorScheme

