import SwiftUI

enum NotchNotice: Equatable {
  case calendar(UpcomingEventCountdown)
  case audioRoute(AudioOutput)
  case sound(Double, muted: Bool)
  case brightness(Double)
  case lowBattery(LowBatteryLevel, percent: Int)

  var duration: Duration {
    switch self {
    case .calendar, .lowBattery: .seconds(5)
    case .audioRoute: .seconds(3)
    case .sound, .brightness: .milliseconds(1_650)
    }
  }

  var summary: String {
    switch self {
    case .calendar(let reminder):
      "\(reminder.event.title), \(reminder.event.start.formatted(date: .omitted, time: .shortened))"
    case .audioRoute(let output): "Audio output: \(output.name)"
    case .sound(let value, let muted):
      muted ? "Sound muted" : "Sound \(Int((value * 100).rounded()))%"
    case .brightness(let value): "Brightness \(Int((value * 100).rounded()))%"
    case .lowBattery(_, let percent): "Low battery, \(percent)% remaining"
    }
  }

  var isCalendar: Bool {
    if case .calendar = self { return true }
    return false
  }
}

struct NotchNoticeRow: View {
  let notice: NotchNotice
  let accent: Color
  let now: Date

  var body: some View {
    Group {
      switch notice {
      case .calendar(let reminder):
        HStack(spacing: 8) {
          Image(systemName: "calendar")
            .foregroundStyle(Color(red: 1, green: 0.57, blue: 0.43))
          VStack(alignment: .leading, spacing: 2) {
            Text(reminder.event.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            Text(reminder.event.start, format: .dateTime.hour().minute())
              .font(.system(size: 9)).foregroundStyle(.white.opacity(0.64))
          }
          Spacer(minLength: 3)
          Text(reminderLabel(reminder))
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color(red: 1, green: 0.68, blue: 0.51))
        }
      case .audioRoute(let output):
        HStack(spacing: 8) {
          Image(systemName: output.icon).foregroundStyle(accent)
          VStack(alignment: .leading, spacing: 2) {
            Text(output.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            Text(output.isBluetooth ? "Bluetooth audio" : "Audio output")
              .font(.system(size: 9)).foregroundStyle(.white.opacity(0.64))
          }
          Spacer(minLength: 3)
          Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
        }
      case .sound(let value, let muted):
        level(
          "Sound", icon: muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
          value: muted ? 0 : value)
      case .brightness(let value):
        level("Brightness", icon: "sun.max.fill", value: value)
      case .lowBattery(let level, let percent):
        let tint =
          level == .critical
          ? Color(red: 1, green: 0.42, blue: 0.38)
          : Color(red: 1, green: 0.74, blue: 0.39)
        self.level(
          "Low Battery", icon: level == .critical ? "battery.0" : "battery.25",
          value: Double(percent) / 100, warning: tint)
      }
    }
    .font(.system(size: 13, weight: .medium))
    .foregroundStyle(.white)
    .padding(.horizontal, 16)
    .frame(height: PanelLayout.noticeHeight)
    .accessibilityElement(children: .combine)
  }

  private func reminderLabel(_ reminder: UpcomingEventCountdown) -> String {
    let seconds = Int(max(0, ceil(reminder.event.start.timeIntervalSince(now))))
    return seconds >= 60 ? "\(Int(ceil(Double(seconds) / 60)))m" : "\(seconds)s"
  }

  private func level(
    _ title: String, icon: String, value: Double, warning: Color? = nil
  ) -> some View {
    HStack(spacing: 7) {
      Image(systemName: icon)
        .foregroundStyle(warning ?? .white)
        .frame(width: 18)
        .accessibilityHidden(true)
      Text(title)
        .font(.system(size: 11, weight: .medium))
      Spacer(minLength: 5)
      Capsule().fill(.white.opacity(0.18))
        .overlay(alignment: .leading) {
          Capsule().fill(warning ?? accent)
            .scaleEffect(x: min(1, max(0, value)), anchor: .leading)
        }
        .frame(width: 88, height: 4)
      Text("\(Int((value * 100).rounded()))%")
        .font(.system(size: 9, design: .monospaced))
        .foregroundStyle(warning ?? .white.opacity(0.72))
        .frame(width: 27, alignment: .trailing)
    }
  }
}
