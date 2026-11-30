import AppKit
import CoreAudio
import EventKit
import IOKit.ps
import Observation

struct BatteryStatus {
  let percent: Int
  let charging: Bool

  var symbol: String {
    if charging { return "battery.100.bolt" }
    switch percent {
    case 76...: return "battery.100"
    case 51...75: return "battery.75"
    case 26...50: return "battery.50"
    case 1...25: return "battery.25"
    default: return "battery.0"
    }
  }

  static func current() -> Self? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
    else { return nil }
    for source in list {
      guard
        let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
          as? [String: Any],
        description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
        let now = description[kIOPSCurrentCapacityKey] as? Int,
        let max = description[kIOPSMaxCapacityKey] as? Int, max > 0
      else { continue }
      return Self(
        percent: now * 100 / max, charging: description[kIOPSIsChargingKey] as? Bool ?? false)
    }
    return nil
  }
}

struct AgendaEvent: Identifiable {
  let id: String
  let title: String
  let calendar: String
  let start: Date
  let end: Date
  let allDay: Bool
  let join: URL?
}

@MainActor
@Observable
final class AgendaController {
  private let store = EKEventStore()
  var access = EKEventStore.authorizationStatus(for: .event)
  var events: [AgendaEvent] = []
  var todayEvents: [AgendaEvent] = []
  var date = Calendar.current.startOfDay(for: Date())
  var loading = false
  var message: String?

  var authorized: Bool { access == .fullAccess }

  func requestAccess() {
    guard !loading else { return }
    loading = true
    Task {
      defer { loading = false }
      do {
        _ = try await store.requestFullAccessToEvents()
        refreshAccess()
      } catch {
        refreshAccess()
        message = "Calendar access could not be requested."
      }
    }
  }

  func refreshAccess() {
    access = EKEventStore.authorizationStatus(for: .event)
    refresh()
  }

  func select(_ date: Date) {
    self.date = Calendar.current.startOfDay(for: date)
    refresh()
  }

  func refresh() {
    guard authorized else {
      events = []
      todayEvents = []
      return
    }
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    events = fetch(for: date, calendar: calendar)
    todayEvents =
      calendar.isDate(date, inSameDayAs: today) ? events : fetch(for: today, calendar: calendar)
  }

  private func fetch(for start: Date, calendar: Calendar) -> [AgendaEvent] {
    guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
    let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
    return store.events(matching: predicate).sorted { $0.startDate < $1.startDate }.enumerated().map
    { index, event in
      AgendaEvent(
        id: "\(event.eventIdentifier ?? "event")-\(index)",
        title: event.title ?? "Untitled event",
        calendar: event.calendar.title,
        start: event.startDate, end: event.endDate, allDay: event.isAllDay,
        join: MeetingLink.find(in: [event.url?.absoluteString, event.location, event.notes])
      )
    }
  }

  func openSettings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
    {
      NSWorkspace.shared.open(url)
    }
  }
}

struct AudioOutput: Identifiable, Equatable {
  let id: AudioDeviceID
  let name: String
}

