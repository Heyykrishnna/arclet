import AppKit
import CoreAudio
import Darwin

struct AppAudioIdentity: Equatable, Sendable {
  let id: String
  let name: String
  let pid: pid_t
  let bundlePath: String

  @MainActor
  static func running() -> [Self] {
    NSWorkspace.shared.runningApplications.compactMap { app in
      guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
        app.activationPolicy != .prohibited, let id = app.bundleIdentifier,
        let name = app.localizedName, let url = app.bundleURL, url.pathExtension == "app"
      else { return nil }
      return Self(id: id, name: name, pid: app.processIdentifier, bundlePath: url.path)
    }
  }
}

struct AppAudioSource: Identifiable, Equatable, Sendable {
  let app: AppAudioIdentity
  let processes: [AudioObjectID]
  let onDefaultOutput: Bool

  var id: String { app.id }
}

enum MixerHAL {
  static let system = AudioObjectID(kAudioObjectSystemObject)
  static let privateMixerUIDPrefix = "local.arclet.app-mixer."

  static func address(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }

  static func read<Value>(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, into value: inout Value
  ) -> Bool {
    var key = address(selector, scope: scope)
    var size = UInt32(MemoryLayout<Value>.size)
    return withUnsafeMutablePointer(to: &value) { pointer in
      AudioObjectGetPropertyData(object, &key, 0, nil, &size, UnsafeMutableRawPointer(pointer))
        == noErr
        && size == UInt32(MemoryLayout<Value>.size)
    }
  }

  static func identifiers(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> [AudioObjectID]? {
    var key = address(selector, scope: scope)
    var size: UInt32 = 0
    let stride = UInt32(MemoryLayout<AudioObjectID>.stride)
    guard AudioObjectGetPropertyDataSize(object, &key, 0, nil, &size) == noErr,
      size <= 65_536, size.isMultiple(of: stride)
    else { return nil }
    if size == 0 { return [] }
    var values = [AudioObjectID](repeating: kAudioObjectUnknown, count: Int(size / stride))
    let status = values.withUnsafeMutableBytes { bytes in
      guard let base = bytes.baseAddress else {
        return OSStatus(kAudioHardwareBadPropertySizeError)
      }
      return AudioObjectGetPropertyData(object, &key, 0, nil, &size, base)
    }
    guard status == noErr, size.isMultiple(of: stride), Int(size / stride) <= values.count
    else { return nil }
    return Array(values.prefix(Int(size / stride)))
  }

  static func channels(_ device: AudioObjectID, scope: AudioObjectPropertyScope) -> [UInt32]? {
    var key = address(kAudioDevicePropertyStreamConfiguration, scope: scope)
    var length: UInt32 = 0
