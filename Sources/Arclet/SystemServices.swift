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

