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

  private var focused: UsageSegment? { legendHover ?? meterHover ?? selected }
  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .easeOut(duration: 0.24)
  }

  private var elapsed: Bool { window.elapsed(at: now) }
  private var usedFraction: Double { min(1, max(0, window.usedPercent / 100)) }
  private var remainingFraction: Double { min(1, max(0, window.remaining / 100)) }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 5) {
        Text(window.label)
          .font(.system(size: 10, weight: .semibold))
          .lineLimit(1)
        Spacer(minLength: 3)
        if !elapsed {
          Text(detail(focused ?? .available))
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(Ink.secondary)
            .lineLimit(1)
            .accessibilityHidden(true)
          GlyphButton(
            icon: display.alternate.icon,
            title: display == .bar ? "Show usage as dots" : "Show usage as a bar", size: 19
          ) { display = display.alternate }
        }
      }
      .frame(height: 19)

      if elapsed {
        Text("Awaiting reset data")
          .font(.system(size: 10))
          .foregroundStyle(Ink.secondary)
          .padding(.top, 2)
          .help(window.resetsAt?.formatted(date: .abbreviated, time: .standard) ?? "")
      } else {
        meter
        HStack(spacing: 4) {
          ForEach(UsageSegment.allCases) { segment in
            legend(segment)
          }
          Spacer(minLength: 4)
          if let reset = window.resetsAt {
            resetLabel(reset)
          }
        }
      }
    }
    .frame(minHeight: elapsed ? 36 : 58, alignment: .topLeading)
  }

  private var meter: some View {
    GeometryReader { geometry in
      UsageTrack(fraction: usedFraction, display: display, focused: focused, tint: tint)
        .animation(motion, value: usedFraction)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
          switch phase {
          case .active(let point):
            meterHover = point.x < geometry.size.width * usedFraction ? .used : .available
          case .ended:
            meterHover = nil
          }
        }
    }
    .frame(height: 17)
    .accessibilityHidden(true)
  }

  private func legend(_ segment: UsageSegment) -> some View {
    let fraction = segment == .used ? usedFraction : remainingFraction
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
    .accessibilityLabel("\(window.label) \(segment.rawValue)")
    .accessibilityValue(detail(segment))
    .accessibilityAddTraits(selected == segment ? .isSelected : [])
  }

  private func detail(_ segment: UsageSegment) -> String {
    let fraction = segment == .used ? usedFraction : remainingFraction
    return fraction.formatted(.percent.precision(.fractionLength(0...1))) + " "
      + segment.rawValue.lowercased()
  }

  private func resetLabel(_ reset: Date) -> some View {
    Text("Resets \(countdown(to: reset))")
      .font(.system(size: 9, weight: .medium))
      .foregroundStyle(resetColor(window.resetLevel(at: now)))
      .monospacedDigit()
      .lineLimit(1)
      .frame(height: 17)
      .help(reset.formatted(date: .abbreviated, time: .standard))
  }

  private func resetColor(_ level: ResetCountdownLevel?) -> Color {
    switch (level, colorScheme == .dark) {
    case (.freshGreen, true): Color(red: 0.22, green: 0.86, blue: 0.52)
    case (.freshGreen, false): Color(red: 0.08, green: 0.58, blue: 0.30)
    case (.softGreen, true): Color(red: 0.48, green: 0.90, blue: 0.44)
    case (.softGreen, false): Color(red: 0.20, green: 0.62, blue: 0.18)
    case (.warmYellow, true): Color(red: 0.97, green: 0.84, blue: 0.32)
    case (.warmYellow, false): Color(red: 0.66, green: 0.48, blue: 0.04)
    case (.amberYellow, true): Color(red: 0.99, green: 0.68, blue: 0.26)
    case (.amberYellow, false): Color(red: 0.74, green: 0.38, blue: 0.04)
    case (.coralRed, true): Color(red: 0.99, green: 0.48, blue: 0.36)
    case (.coralRed, false): Color(red: 0.80, green: 0.26, blue: 0.16)
    case (.urgentRed, true): Color(red: 0.98, green: 0.32, blue: 0.36)
    case (.urgentRed, false): Color(red: 0.78, green: 0.14, blue: 0.18)
    case (nil, _): Ink.secondary
    }
  }

  private func countdown(to reset: Date) -> String {
    let seconds = max(1, reset.timeIntervalSince(now).rounded(.up))
    return Duration.seconds(seconds).formatted(
      .units(
        allowed: [.days, .hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2,
        zeroValueUnits: .hide, fractionalPart: .hide)
    )
  }
}

private struct UsageTrack: View, Animatable {
  var fraction: Double
  let display: UsageDisplay
  let focused: UsageSegment?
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
