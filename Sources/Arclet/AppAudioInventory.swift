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
    guard AudioObjectGetPropertyDataSize(device, &key, 0, nil, &length) == noErr,
      let offset = MemoryLayout<AudioBufferList>.offset(of: \.mBuffers),
      Int(length) >= offset, length <= 65_536
    else { return nil }
    let capacity = Int(length)
    let memory = UnsafeMutableRawPointer.allocate(
      byteCount: capacity, alignment: MemoryLayout<AudioBufferList>.alignment)
    defer { memory.deallocate() }
    guard AudioObjectGetPropertyData(device, &key, 0, nil, &length, memory) == noErr,
      (offset...capacity).contains(Int(length))
    else { return nil }
    let buffers = memory.bindMemory(to: AudioBufferList.self, capacity: 1)
    let count = Int(buffers.pointee.mNumberBuffers)
    guard count <= (Int(length) - offset) / MemoryLayout<AudioBuffer>.stride else { return nil }
    return UnsafeMutableAudioBufferListPointer(buffers).map(\.mNumberChannels)
  }
}

enum AppAudioInventory {
  @available(macOS 15, *)
  static func scan(apps: [AppAudioIdentity], output: AudioDeviceID) -> [AppAudioSource]? {
    guard
      let objects = MixerHAL.identifiers(MixerHAL.system, kAudioHardwarePropertyProcessObjectList)
    else { return nil }
    let owners = apps.sorted { $0.id.count > $1.id.count }
    var seen: [String: (AppAudioIdentity, [AudioObjectID], Bool, Bool)] = [:]
    for object in objects where object != kAudioObjectUnknown {
      var pid: pid_t = 0
      guard MixerHAL.read(object, kAudioProcessPropertyPID, into: &pid), pid > 0,
        pid != ProcessInfo.processInfo.processIdentifier
      else { continue }
      var bundle: CFString?
      _ = MixerHAL.read(object, kAudioProcessPropertyBundleID, into: &bundle)
      let bundleID = bundle.map { $0 as String }
      let app =
        owners.first { $0.pid == pid }
        ?? owners.first { candidate in
          bundleID.map { $0 == candidate.id || $0.hasPrefix(candidate.id + ".") } == true
        }
        ?? ownerByExecutable(pid, apps: owners)
      guard let app else { continue }

      var running: UInt32 = 0
      let active =
        MixerHAL.read(object, kAudioProcessPropertyIsRunningOutput, into: &running)
        && running != 0
      let devices =
        active
        ? MixerHAL.identifiers(
          object, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeOutput)
        : nil
      let routesElsewhere = active && devices?.contains(where: { $0 != output }) == true
      var item = seen[app.id] ?? (app, [], false, false)
      item.1.append(object)
      item.2 = item.2 || active
      item.3 = item.3 || routesElsewhere
      seen[app.id] = item
    }
    return seen.values.filter { $0.2 }.map { app, processes, _, routesElsewhere in
      AppAudioSource(app: app, processes: processes.sorted(), onDefaultOutput: !routesElsewhere)
    }.sorted { first, second in
      let order = first.app.name.localizedStandardCompare(second.app.name)
      return order == .orderedSame ? first.id < second.id : order == .orderedAscending
    }
  }

  @MainActor
  static func isOutputtingAudio(bundleIdentifier: String) -> Bool {
    guard #available(macOS 14.2, *),
      let objects = MixerHAL.identifiers(MixerHAL.system, kAudioHardwarePropertyProcessObjectList)
    else { return false }
    let apps = AppAudioIdentity.running().filter { $0.id == bundleIdentifier }
    let pids = Set(apps.map(\.pid))
    for object in objects where object != kAudioObjectUnknown {
      var pid: pid_t = 0
      guard MixerHAL.read(object, kAudioProcessPropertyPID, into: &pid), pid > 0,
        pid != ProcessInfo.processInfo.processIdentifier
      else { continue }
      var matched = pids.contains(pid)
      if !matched {
        var bundle: CFString?
        if MixerHAL.read(object, kAudioProcessPropertyBundleID, into: &bundle), let bundle {
          let value = bundle as String
          if value == bundleIdentifier || value.hasPrefix(bundleIdentifier + ".") {
            matched = true
          }
        }
      }
      if !matched, !apps.isEmpty, ownerByExecutable(pid, apps: apps) != nil {
        matched = true
      }
      guard matched else { continue }
      var running: UInt32 = 0
      if MixerHAL.read(object, kAudioProcessPropertyIsRunningOutput, into: &running), running != 0 {
        return true
      }
    }
    return false
  }

  private static func ownerByExecutable(_ pid: pid_t, apps: [AppAudioIdentity]) -> AppAudioIdentity?
  {
    var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    let size = path.withUnsafeMutableBytes { bytes in
      proc_pidpath(pid, bytes.baseAddress, UInt32(bytes.count))
    }
    guard size > 0,
      let executable = path.withUnsafeBufferPointer({ buffer in
        buffer.baseAddress.flatMap { String(validatingCString: $0) }
      })
    else { return nil }
    return apps.filter { executable.hasPrefix($0.bundlePath + "/") }
      .max { $0.bundlePath.count < $1.bundlePath.count }
  }
}
