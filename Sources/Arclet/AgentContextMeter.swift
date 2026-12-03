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
        }
    }
    .frame(height: 17)
    .accessibilityHidden(true)
  }

  private func legend(_ segment: ContextSegment, usage: AgentContextUsage) -> some View {
    let fraction = segment == .used ? usage.usedFraction : usage.remainingFraction
    let active = focused == segment
    return Button {
      selected = selected == segment ? nil : segment
    } label: {
      HStack(spacing: 4) {
        Circle()
          .fill(segment == .used ? tint : Ink.secondary.opacity(0.58))
          .frame(width: 5, height: 5)
        Text(segment.rawValue).lineLimit(1)
        Text(fraction, format: .percent.precision(.fractionLength(0...1)))
          .monospacedDigit()
      }
      .padding(.horizontal, 6)
      .frame(height: 17)
      .foregroundStyle(active ? Ink.text : Ink.secondary)
      .font(.system(size: 9, weight: .medium))
      .contentShape(Rectangle())
    }
    .buttonStyle(SurfaceButton(selected: active, accent: tint, radius: 5, restingGlass: false))
    .onHover { inside in
      if inside { legendHover = segment } else if legendHover == segment { legendHover = nil }
    }
    .accessibilityLabel(segment.rawValue)
    .accessibilityValue(detail(segment, usage: usage))
    .accessibilityAddTraits(selected == segment ? .isSelected : [])
  }

  private func detail(_ segment: ContextSegment, usage: AgentContextUsage) -> String {
    let amount = segment == .used ? usage.used : usage.remaining
    if let amount { return "\(amount.formatted()) tokens \(segment.rawValue.lowercased())" }
    let fraction = segment == .used ? usage.usedFraction : usage.remainingFraction
    return fraction.formatted(.percent.precision(.fractionLength(0...1))) + " "
      + segment.rawValue.lowercased()
  }
}

private struct ContextTrack: View, Animatable {
  var fraction: Double
  let display: ContextDisplay
  let focused: ContextSegment?
  let tint: Color

  nonisolated var animatableData: Double {
    get { fraction }
    set { fraction = newValue }
  }

  var body: some View {
    let track = Ink.secondary.opacity(focused == .used ? 0.14 : 0.36)
    let fill = tint.opacity(focused == .available ? 0.42 : 1)
    Canvas { context, size in
      let usedWidth = min(1, max(0, fraction)) * size.width
      switch display {
      case .bar:
        let height: CGFloat = 10
        let rail = CGRect(x: 0, y: (size.height - height) / 2, width: size.width, height: height)
        let rounded = Path(roundedRect: rail, cornerRadius: height / 2)
        context.clip(to: rounded)
        context.fill(rounded, with: .color(track))
        context.fill(
          Path(CGRect(x: 0, y: rail.minY, width: usedWidth, height: height)), with: .color(fill))
      case .dots:
        let columns = max(1, Int(size.width / 7))
        let pitch = size.width / CGFloat(columns)
        for column in 0..<columns {
          let center = (CGFloat(column) + 0.5) * pitch
          for row in 0..<3 {
            let y = (CGFloat(row) + 0.5) * size.height / 3
            let dot = CGRect(x: center - 1.6, y: y - 1.6, width: 3.2, height: 3.2)
            context.fill(Path(ellipseIn: dot), with: .color(center <= usedWidth ? fill : track))
          }
        }
      }
    }
  }
}
