import SwiftUI

struct SystemMonitorCards: View {
  let active: Bool
  @ViewState private var readings: [SystemMonitorReading] = []
  @Environment(\.notchSnapshot) private var snapshot

  var body: some View {
    SystemMonitorReadings(readings: readings)
      .task(id: active && !snapshot) {
        guard active, !snapshot else { return }
        var sampler = SystemMonitorSampler()
        while !Task.isCancelled {
          let reading = sampler.sample()
          let cutoff = reading.time - SystemMonitorSampler.historyDuration
          readings = Array(readings.drop(while: { $0.time < cutoff })) + [reading]
          do {
            try await Task.sleep(for: .seconds(1))
          } catch {
            return
          }
        }
      }
  }
}

struct SystemMonitorReadings: View {
  let readings: [SystemMonitorReading]
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let light = scheme == .light
    let memory = readings.last?.memory
    VStack(spacing: 9) {
      row(
        "CPU", icon: "cpu",
        tint: light
          ? Color(red: 0.11, green: 0.43, blue: 0.33) : Color(red: 0.46, green: 0.91, blue: 0.74),
        values: \.cpu, detail: "Active CPU across all cores, measured over the last second.")
      row(
        "Memory", icon: "memorychip",
        tint: light
          ? Color(red: 0.50, green: 0.30, blue: 0.09) : Color(red: 1, green: 0.76, blue: 0.42),
        values: \.memory?.fraction,
        detail: memory.map {
          "\(ByteCountFormatter.string(fromByteCount: Int64($0.usedBytes), countStyle: .memory)) in use of \(ByteCountFormatter.string(fromByteCount: Int64($0.totalBytes), countStyle: .memory))"
        } ?? "Physical memory in use.")
    }
  }

  private func row(
    _ title: String, icon: String, tint: Color, values: KeyPath<SystemMonitorReading, Double?>,
    detail: String
  ) -> some View {
    let value = readings.last?[keyPath: values]
    let label = value.map { $0.formatted(.percent.precision(.fractionLength(0))) }
    return Card(tint: tint, padding: 9) {
      VStack(spacing: 5) {
        HStack(spacing: 5) {
          Image(systemName: icon)
            .font(.system(size: 11, weight: .semibold))
            .frame(width: 14)
          Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Ink.secondary)
            .lineLimit(1)
          Spacer(minLength: 0)
          Text(label ?? "—")
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .foregroundStyle(tint)
            .lineLimit(1)
            .frame(width: 36, alignment: .trailing)
        }
        Rectangle().fill(Ink.line).frame(height: 1)
        SystemMonitorHistory(readings: readings, values: values, tint: tint)
          .accessibilityHidden(true)
      }
    }
    .help("\(detail) Chart shows the last minute.")
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(label ?? "Waiting for a reading")
    .accessibilityHint(detail)
  }
}

private struct SystemMonitorHistory: View {
  let readings: [SystemMonitorReading]
  let values: KeyPath<SystemMonitorReading, Double?>
  let tint: Color

  var body: some View {
    Canvas { context, size in
      guard let latest = readings.last else { return }
      let bottom = max(1, size.height - 1.5)
      var segments = [[CGPoint]]()
      var current = [CGPoint]()
      var previousTime: TimeInterval?
      for reading in readings {
        if reading[keyPath: values] == nil || previousTime.map({ reading.time - $0 > 2.5 }) == true
        {
          if !current.isEmpty { segments.append(current) }
          current.removeAll(keepingCapacity: true)
        }
        if let value = reading[keyPath: values] {
          let age = (latest.time - reading.time) / SystemMonitorSampler.historyDuration
          current.append(
            CGPoint(x: max(1, (1 - age) * (size.width - 1.5)), y: bottom - value * (bottom - 1)))
        }
        previousTime = reading.time
      }
      if !current.isEmpty { segments.append(current) }
      for points in segments {
        guard let first = points.first, let last = points.last else { continue }
        if points.count == 1 {
          let dot = CGRect(x: first.x - 1.5, y: first.y - 1.5, width: 3, height: 3)
          context.fill(Path(ellipseIn: dot), with: .color(tint))
          continue
        }
        let line = Path { path in
          path.move(to: first)
          path.addLines(Array(points.dropFirst()))
        }
        var area = line
        area.addLine(to: CGPoint(x: last.x, y: bottom))
        area.addLine(to: CGPoint(x: first.x, y: bottom))
        area.closeSubpath()
        context.fill(
          area,
          with: .linearGradient(
            Gradient(colors: [tint.opacity(0.33), tint.opacity(0.025)]), startPoint: .zero,
            endPoint: CGPoint(x: 0, y: bottom)))
        context.stroke(
          line, with: .color(tint),
          style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
      }
    }
  }
}
