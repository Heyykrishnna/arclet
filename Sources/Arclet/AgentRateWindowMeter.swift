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

