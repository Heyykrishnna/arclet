import SwiftUI

enum NotchNotice: Equatable {
  case calendar(UpcomingEventCountdown)
  case audioRoute(AudioOutput)
  case sound(Double, muted: Bool)
  case brightness(Double)

  var duration: Duration {
    switch self {
    case .calendar: .seconds(5)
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
