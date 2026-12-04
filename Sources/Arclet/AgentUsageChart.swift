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
