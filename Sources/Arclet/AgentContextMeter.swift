import SwiftUI

private enum ContextDisplay: String {
  case bar, dots

  var alternate: Self { self == .bar ? .dots : .bar }
  var icon: String { self == .bar ? "chart.bar.xaxis" : "circle.grid.3x3.fill" }
}

private enum ContextSegment: String, CaseIterable, Identifiable {
  case used = "Used"
  case available = "Available"

  var id: Self { self }
}

struct AgentContextMeter: View {
  let session: AgentSessionUsage?
  let tint: Color
  @AppStorage("agentContextDisplay") private var display = ContextDisplay.bar
  @ViewState private var selected: ContextSegment?
  @ViewState private var legendHover: ContextSegment?
  @ViewState private var meterHover: ContextSegment?
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  private var focused: ContextSegment? { legendHover ?? meterHover ?? selected }
  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .easeOut(duration: 0.24)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 5) {
        Text("Context window").font(.system(size: 10, weight: .semibold))
        Spacer(minLength: 3)
        if let usage = AgentContextUsage(session: session) {
          Text(detail(focused ?? .available, usage: usage))
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(Ink.secondary)
            .lineLimit(1)
            .accessibilityHidden(true)
          GlyphButton(
            icon: display.alternate.icon,
            title: display == .bar ? "Show context as dots" : "Show context as a bar", size: 19
          ) { display = display.alternate }
        }
      }
      .frame(height: 19)

      if let usage = AgentContextUsage(session: session) {
        meter(usage)
        HStack(spacing: 4) {
          ForEach(ContextSegment.allCases) { segment in
            legend(segment, usage: usage)
          }
        }
      } else {
        Text(
          session?.contextCapacity.map { "\($0.formatted()) tokens · usage unavailable" }
            ?? "Context usage unavailable"
        )
        .font(.system(size: 10))
        .foregroundStyle(Ink.secondary)
        .lineLimit(2)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 5)
      }
    }
    .frame(height: 60, alignment: .topLeading)
  }

  private func meter(_ usage: AgentContextUsage) -> some View {
    GeometryReader { geometry in
      ContextTrack(fraction: usage.usedFraction, display: display, focused: focused, tint: tint)
        .animation(motion, value: usage.usedFraction)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
          switch phase {
          case .active(let point):
            meterHover = point.x < geometry.size.width * usage.usedFraction ? .used : .available
          case .ended:
            meterHover = nil
          }
