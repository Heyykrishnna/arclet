import SwiftUI

struct AgentUsageChart: View {
  let days: [AgentUsageDay]
  let tint: Color
  @ViewState private var selected: Int?

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack(spacing: 3) {
        Text("Last 7 days").font(.system(size: 10, weight: .semibold))
        Spacer(minLength: 2)
        if let selected, days.indices.contains(selected) {
          let day = days[selected]
          Text(
            "\(day.date.formatted(.dateTime.weekday(.abbreviated))) · \(day.tokens?.formatted() ?? "No local data")"
          )
          .monospacedDigit()
        } else {
          Text("Local tokens")
        }
      }
      .font(.system(size: 9)).foregroundStyle(Ink.secondary)
      if days.contains(where: { $0.tokens != nil }) {
        chart
          .frame(height: 39)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel("Daily tokens from recent local agent logs")
          .accessibilityValue(accessibilitySummary)
      } else {
        Text(days.isEmpty ? "Reading local usage…" : "No recent local token history.")
          .font(.system(size: 10)).foregroundStyle(Ink.secondary)
          .frame(height: 35, alignment: .leading)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var accessibilitySummary: String {
    days.map { day in
      let label = day.date.formatted(.dateTime.weekday(.wide))
      return "\(label): \(day.tokens?.formatted() ?? "No local data")"
    }.joined(separator: ", ")
  }

  private var chart: some View {
    GeometryReader { proxy in
      let width = max(1, proxy.size.width)
      Canvas { context, size in
        let maximum = Double(max(1, days.compactMap(\.tokens).max() ?? 0))
        let spacing = (size.width - 6) / CGFloat(max(1, days.count - 1))
        let baseline = size.height - 3
        var previous: CGPoint?
        for (index, day) in days.enumerated() {
          let x = 3 + CGFloat(index) * spacing
          guard let tokens = day.tokens else {
            context.fill(
              Path(ellipseIn: CGRect(x: x - 1, y: baseline - 1, width: 2, height: 2)),
              with: .color(Ink.secondary.opacity(0.38)))
            previous = nil
            continue
          }
          let point = CGPoint(x: x, y: baseline - (baseline - 4) * Double(tokens) / maximum)
          if let previous {
            let midpoint = (previous.x + point.x) / 2
            var line = Path()
            line.move(to: previous)
            line.addCurve(
              to: point, control1: CGPoint(x: midpoint, y: previous.y),
              control2: CGPoint(x: midpoint, y: point.y))
            var fill = line
            fill.addLine(to: CGPoint(x: point.x, y: baseline))
            fill.addLine(to: CGPoint(x: previous.x, y: baseline))
            fill.closeSubpath()
            context.fill(
              fill,
              with: .linearGradient(
                Gradient(colors: [tint.opacity(0.40), tint.opacity(0.02)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: baseline)))
            context.stroke(line, with: .color(tint), lineWidth: 1.4)
          }
          let diameter: CGFloat = selected == index ? 5 : 3
          context.fill(
            Path(
              ellipseIn: CGRect(
                x: point.x - diameter / 2, y: point.y - diameter / 2, width: diameter,
                height: diameter)),
            with: .color(tint))
          previous = point
        }
      }
      .contentShape(Rectangle())
      .onContinuousHover { phase in
        if case .active(let position) = phase {
          let fraction = min(1, max(0, (position.x - 3) / max(1, width - 6)))
          let index = Int((fraction * Double(days.count - 1)).rounded())
          if selected != index { selected = index }
        } else {
          selected = nil
        }
      }
    }
  }
}
