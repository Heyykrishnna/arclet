import AppKit
import AudioToolbox
import CoreAudio
import EventKit
import IOKit.ps
import Observation

struct BatteryStatus: Equatable {
  let percent: Int
  let charging: Bool
  var onACPower: Bool = false
  var timeRemainingMinutes: Int? = nil

  var pluggedIn: Bool { charging || onACPower }

  var symbol: String {
    if pluggedIn { return "battery.100.bolt" }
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
      let powerState = description[kIOPSPowerSourceStateKey] as? String
      let onAC = powerState == kIOPSACPowerValue
      let isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
      let rawMinutes =
        onAC
        ? description[kIOPSTimeToFullChargeKey] as? Int
        : description[kIOPSTimeToEmptyKey] as? Int
      let minutes = rawMinutes.flatMap { $0 > 0 && $0 < 6_000 ? $0 : nil }
      return Self(
        percent: min(100, Swift.max(0, now * 100 / max)),
        charging: isCharging,
        onACPower: onAC,
        timeRemainingMinutes: minutes)
    }
    return nil
  }
}

enum PowerTransition: Equatable, Sendable {
  case connected
  case disconnected

  static func detect(from previous: BatteryStatus?, to current: BatteryStatus?) -> Self? {
    guard let previous, let current else { return nil }
    if !previous.pluggedIn && current.pluggedIn { return .connected }
    if previous.pluggedIn && !current.pluggedIn { return .disconnected }
    return nil
  }
}

struct PowerHUDState: Equatable {
  let id = UUID()
  let connected: Bool
  let percent: Int
  let timeRemainingMinutes: Int?
}

@MainActor
final class BatteryMonitor {
  private var runLoopSource: CFRunLoopSource?
  private var lastStatus: BatteryStatus?
  private let onChange: @MainActor (BatteryStatus?, PowerTransition?) -> Void

  init(onChange: @escaping @MainActor (BatteryStatus?, PowerTransition?) -> Void) {
    self.onChange = onChange
  }

  func start() {
    guard runLoopSource == nil else { return }
    lastStatus = BatteryStatus.current()
    onChange(lastStatus, nil)
    let context = Unmanaged.passUnretained(self).toOpaque()
    if let source = IOPSNotificationCreateRunLoopSource(
      { context in
        guard let context else { return }
        let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
        MainActor.assumeIsolated { monitor.handlePowerNotification() }
      }, context)?.takeRetainedValue()
    {
      runLoopSource = source
      CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
  }

  func stop() {
    if let source = runLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
      runLoopSource = nil
    }
  }

  func refresh() {
    handlePowerNotification()
  }

  private func handlePowerNotification() {
    let next = BatteryStatus.current()
    let transition = PowerTransition.detect(from: lastStatus, to: next)
    if next != lastStatus || transition != nil {
      lastStatus = next
      onChange(next, transition)
    }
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

  var compactLabel: String { "\(secondsRemaining)s" }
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

  func upcomingCountdown(at date: Date, window: TimeInterval = 60) -> UpcomingEventCountdown? {
    Self.upcomingCountdown(in: todayEvents, at: date, window: window)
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
  var isBluetooth = false

  var icon: String {
    let deviceName = name.lowercased()
    if deviceName.contains("airpods max") { return "airpods.max" }
    if deviceName.contains("airpods pro") { return "airpodspro" }
    if deviceName.contains("airpods") { return "airpods" }
    return isBluetooth ? "headphones" : "speaker.wave.2"
  }
}

@MainActor
@Observable
final class AudioOutputs {
  private let system = AudioObjectID(kAudioObjectSystemObject)
  private var observers: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
  private var deviceObservers:
    [(AudioDeviceID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
  private var initializedVolume = false
  var devices: [AudioOutput] = []
  var selected = AudioDeviceID(0)
  var volume = 0.5
  var muted = false
  var volumeControlSupported = false
  var message: String?
  var onVolumeChanged: (@MainActor () -> Void)?
  var onOutputChanged: (@MainActor (AudioOutput) -> Void)?

  var selectedOutput: AudioOutput? { devices.first { $0.id == selected } }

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
    clearDeviceObservers()
  }

  func refresh() {
    let previousOutput = selectedOutput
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
      var uid: CFString?
      if MixerHAL.read(id, kAudioDevicePropertyDeviceUID, into: &uid),
        let uid, (uid as String).hasPrefix(MixerHAL.privateMixerUIDPrefix)
      {
        return nil
      }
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
      var transportAddress = address(kAudioDevicePropertyTransportType)
      var transport: UInt32 = 0
      var transportSize = UInt32(MemoryLayout<UInt32>.size)
      let transportRead = AudioObjectGetPropertyData(
        id, &transportAddress, 0, nil, &transportSize, &transport)
      let isBluetooth =
        transportRead == noErr
        && (transport == kAudioDeviceTransportTypeBluetooth
          || transport == kAudioDeviceTransportTypeBluetoothLE)
      return AudioOutput(id: id, name: name.takeRetainedValue() as String, isBluetooth: isBluetooth)
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    if devices != nextDevices { devices = nextDevices }

    var defaultAddress = address(kAudioHardwarePropertyDefaultOutputDevice)
    var device = AudioDeviceID(0)
    var deviceSize = UInt32(MemoryLayout.size(ofValue: device))
    if AudioObjectGetPropertyData(system, &defaultAddress, 0, nil, &deviceSize, &device) == noErr,
      selected != device
    {
      selected = device
      initializedVolume = false
      observeDevice(device)
    }
    refreshVolume(notify: false)
    if let previousOutput, let output = selectedOutput, previousOutput.id != output.id,
      previousOutput.isBluetooth || output.isBluetooth
    {
      onOutputChanged?(output)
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

  func setVolume(_ value: Double) {
    guard selected != 0, volumeControlSupported else { return }
    let clamped = min(1, max(0, value))
    var scalar = Float32(clamped)
    var property = address(
      kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
    let size = UInt32(MemoryLayout<Float32>.size)
    if AudioObjectSetPropertyData(selected, &property, 0, nil, size, &scalar) == noErr {
      volume = clamped
      if muted && clamped > 0 { setMute(false) }
      onVolumeChanged?()
    }
  }

  func toggleMute() {
    guard selected != 0 else { return }
    setMute(!muted)
  }

  private func setMute(_ nextMuted: Bool) {
    var muteAddress = address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
    var settable: DarwinBoolean = false
    guard AudioObjectIsPropertySettable(selected, &muteAddress, &settable) == noErr,
      settable.boolValue
    else { return }
    var raw: UInt32 = nextMuted ? 1 : 0
    let size = UInt32(MemoryLayout<UInt32>.size)
    if AudioObjectSetPropertyData(selected, &muteAddress, 0, nil, size, &raw) == noErr {
      muted = nextMuted
      onVolumeChanged?()
    }
  }

  private func observeDevice(_ device: AudioDeviceID) {
    clearDeviceObservers()
    guard device != 0 else { return }
    for selector in [
      kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute,
    ] {
      var property = address(selector, scope: kAudioDevicePropertyScopeOutput)
      let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.refreshVolume(notify: true) }
      }
      if AudioObjectAddPropertyListenerBlock(device, &property, .main, listener) == noErr {
        deviceObservers.append((device, property, listener))
      }
    }
  }

  private func clearDeviceObservers() {
    for (device, property, listener) in deviceObservers {
      var property = property
      AudioObjectRemovePropertyListenerBlock(device, &property, .main, listener)
    }
    deviceObservers.removeAll()
  }

  private func refreshVolume(notify: Bool) {
    guard selected != 0 else {
      volumeControlSupported = false
      return
    }
    var property = address(
      kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
    var settable: DarwinBoolean = false
    let hasVol = AudioObjectHasProperty(selected, &property)
    let canSet =
      hasVol
      && AudioObjectIsPropertySettable(selected, &property, &settable) == noErr
      && settable.boolValue
    volumeControlSupported = canSet

    var changed = false
    if hasVol {
      var scalar: Float32 = 0
      var size = UInt32(MemoryLayout<Float32>.size)
      if AudioObjectGetPropertyData(selected, &property, 0, nil, &size, &scalar) == noErr {
        let next = Double(min(1, max(0, scalar)))
        if abs(next - volume) > 0.005 {
          volume = next
          changed = true
        }
      }
    }
    var muteAddress = address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
    var rawMute: UInt32 = 0
    var muteSize = UInt32(MemoryLayout<UInt32>.size)
    if AudioObjectHasProperty(selected, &muteAddress),
      AudioObjectGetPropertyData(selected, &muteAddress, 0, nil, &muteSize, &rawMute) == noErr
    {
      let nextMuted = rawMute != 0
      if nextMuted != muted {
        muted = nextMuted
        changed = true
      }
    } else if muted {
      muted = false
    }
    if notify && changed && initializedVolume {
      onVolumeChanged?()
    }
    initializedVolume = true
  }

  private func address(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }
}
