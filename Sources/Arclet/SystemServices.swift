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

struct AgendaEvent: Identifiable, Equatable {
  let id: String
  let title: String
  let calendar: String
  let start: Date
  let end: Date
  let allDay: Bool
  let join: URL?
}

struct UpcomingEventCountdown: Equatable {
  let event: AgendaEvent
  let secondsRemaining: Int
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

  static func upcomingCountdown(
    in events: [AgendaEvent], at date: Date, window: TimeInterval = 60
  ) -> UpcomingEventCountdown? {
    let candidate = events.first { event in
      guard !event.allDay else { return false }
      let remaining = event.start.timeIntervalSince(date)
      return remaining > 0 && remaining <= window
    }
    guard let candidate else { return nil }
    let seconds = max(1, Int(ceil(candidate.start.timeIntervalSince(date))))
    return UpcomingEventCountdown(event: candidate, secondsRemaining: seconds)
  }

  func upcomingCountdown(at date: Date) -> UpcomingEventCountdown? {
    Self.upcomingCountdown(in: todayEvents, at: date)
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

@MainActor
@Observable
final class AudioOutputs {
  private let system = AudioObjectID(kAudioObjectSystemObject)
  private var observers: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
  var devices: [AudioOutput] = []
  var selected = AudioDeviceID(0)
  var message: String?

  func start() {
    guard observers.isEmpty else { return }
    for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
      var property = address(selector)
      let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.refresh() }
      }
      if AudioObjectAddPropertyListenerBlock(system, &property, .main, listener) == noErr {
        observers.append((property, listener))
      }
    }
    refresh()
  }

  func stop() {
    for (property, listener) in observers {
      var property = property
      AudioObjectRemovePropertyListenerBlock(system, &property, .main, listener)
    }
    observers.removeAll()
  }

  func refresh() {
    var property = address(kAudioHardwarePropertyDevices)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr,
      size > 0, size <= 65_536
    else {
      devices = []
      return
    }
    let stride = MemoryLayout<AudioDeviceID>.stride
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / stride)
    let status = ids.withUnsafeMutableBytes { buffer -> OSStatus in
      guard let pointer = buffer.baseAddress else { return -1 }
      return AudioObjectGetPropertyData(system, &property, 0, nil, &size, pointer)
    }
    guard status == noErr else { return }
    let nextDevices: [AudioOutput] = ids.compactMap { id in
      var streams = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
      var streamSize: UInt32 = 0
      guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize) == noErr,
        streamSize > 0
      else { return nil }
      var nameAddress = address(kAudioObjectPropertyName)
      var name: Unmanaged<CFString>?
      var nameSize = UInt32(MemoryLayout.size(ofValue: name))
      guard AudioObjectGetPropertyData(id, &nameAddress, 0, nil, &nameSize, &name) == noErr,
        let name
      else { return nil }
      return AudioOutput(id: id, name: name.takeRetainedValue() as String)
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    if devices != nextDevices { devices = nextDevices }

    var defaultAddress = address(kAudioHardwarePropertyDefaultOutputDevice)
    var device = AudioDeviceID(0)
    var deviceSize = UInt32(MemoryLayout.size(ofValue: device))
    if AudioObjectGetPropertyData(system, &defaultAddress, 0, nil, &deviceSize, &device) == noErr,
      selected != device
    {
      selected = device
    }
  }

  func select(_ output: AudioOutput) {
    var property = address(kAudioHardwarePropertyDefaultOutputDevice)
    var id = output.id
    let size = UInt32(MemoryLayout.size(ofValue: id))
    if AudioObjectSetPropertyData(system, &property, 0, nil, size, &id) == noErr {
      message = nil
      refresh()
    } else {
      message = "macOS could not switch to \(output.name)."
    }
  }

  private func address(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }
}
