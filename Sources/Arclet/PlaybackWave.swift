import AppKit
import CoreAudio
import SwiftUI
import os

struct PlaybackLevels: Sendable {
  var loudness: Double
  var peak: Double
  var sampledAt: TimeInterval

  static func measure(_ samples: UnsafeBufferPointer<Float>) -> (loudness: Double, peak: Double) {
    var sum: Float = 0
    var peak: Float = 0
    var count = 0
    for index in stride(from: 0, to: samples.count, by: max(1, samples.count / 160)) {
      let sample = samples[index].isFinite ? min(1, abs(samples[index])) : 0
      sum += sample * sample
      peak = max(peak, sample)
      count += 1
    }
    let rms = sqrt(Double(sum) / Double(max(1, count)))
    return (min(1, rms * 3.3), min(1, Double(peak) * 1.25))
  }
}

final class PlaybackMeter: Sendable {
  private let storage = OSAllocatedUnfairLock<PlaybackLevels?>(initialState: nil)
  private let driver = PlaybackTapDriver()

  var levels: PlaybackLevels? {
    let now = ProcessInfo.processInfo.systemUptime
    return storage.withLock { value in
      guard let value, now - value.sampledAt < 0.24 else { return nil }
      return value
    }
  }

  @MainActor
  func update(enabled: Bool, player: Player?, at time: TimeInterval) {
    let target = enabled ? player : nil
    let process = target.flatMap { player in
      NSRunningApplication.runningApplications(withBundleIdentifier: player.id).first
        .map { PlaybackTapTarget(player: player, pid: $0.processIdentifier) }
    }
    Task { await driver.update(to: process, at: time, meter: self) }
  }

  fileprivate func clear() {
    storage.withLock { $0 = nil }
  }

  fileprivate func measure(_ input: UnsafePointer<AudioBufferList>) {
    let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
    guard let first = buffers.first, let bytes = first.mData else { return }
    let count = Int(first.mDataByteSize) / MemoryLayout<Float>.stride
    guard count > 0 else { return }
    let samples = UnsafeBufferPointer(
      start: bytes.assumingMemoryBound(to: Float.self), count: count)
    let measured = PlaybackLevels.measure(samples)
    let now = ProcessInfo.processInfo.systemUptime
    _ = storage.withLockIfAvailable { value in
      let old = value?.loudness ?? 0
      let blend = measured.loudness >= old ? 0.55 : 0.16
      value = PlaybackLevels(
        loudness: old + (measured.loudness - old) * blend, peak: measured.peak, sampledAt: now)
    }
  }
}

private struct PlaybackTapTarget: Equatable, Sendable {
  let player: Player
  let pid: pid_t
}

private actor PlaybackTapDriver {
  private var target: PlaybackTapTarget?
  private var lastUpdate: TimeInterval = -.infinity
  private var retryAfter: TimeInterval = 0
  private var session: PlaybackTap?

  func update(to next: PlaybackTapTarget?, at time: TimeInterval, meter: PlaybackMeter) {
    guard time >= lastUpdate else { return }
    lastUpdate = time
    if target != next {
      session = nil
      meter.clear()
      target = next
      retryAfter = 0
    }
    guard let next, session == nil, time >= retryAfter, #available(macOS 14.2, *) else { return }
    retryAfter = time + 15
    session = PlaybackTap(target: next, meter: meter)
  }
}

private final class PlaybackTap {
  private var tapID = AudioObjectID(kAudioObjectUnknown)
  private var deviceID = AudioObjectID(kAudioObjectUnknown)
  private var procedure: AudioDeviceIOProcID?
  private var started = false
  private var closed = false

  @available(macOS 14.2, *)
  init?(target: PlaybackTapTarget, meter: PlaybackMeter) {
    let processes = Self.processes(for: target)
    guard !processes.isEmpty else { return nil }
    let description = CATapDescription(monoMixdownOfProcesses: processes)
    description.name = "Arclet Playback Wave"
    description.isPrivate = true
    description.muteBehavior = .unmuted
    guard AudioHardwareCreateProcessTap(description, &tapID) == noErr else { return nil }

    var format = AudioStreamBasicDescription()
    var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
    var formatAddress = Self.address(kAudioTapPropertyFormat)
    guard AudioObjectGetPropertyData(tapID, &formatAddress, 0, nil, &formatSize, &format) == noErr,
      format.mFormatID == kAudioFormatLinearPCM,
      format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
      format.mBitsPerChannel == 32
    else {
      close()
      return nil
    }
    let aggregate: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Arclet Playback Wave",
      kAudioAggregateDeviceUIDKey: UUID().uuidString,
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceTapAutoStartKey: true,
      kAudioAggregateDeviceTapListKey: [
        [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]
      ],
    ]
    guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &deviceID) == noErr,
      AudioDeviceCreateIOProcIDWithBlock(
        &procedure, deviceID, nil,
        { [weak meter] _, input, _, _, _ in
          meter?.measure(input)
        }) == noErr,
      let procedure,
      AudioDeviceStart(deviceID, procedure) == noErr
    else {
      close()
      return nil
    }
    started = true
  }

  deinit {
    if #available(macOS 14.2, *) { close() }
  }

  @available(macOS 14.2, *)
  private func close() {
    guard !closed else { return }
    closed = true
    if let procedure {
      if started { AudioDeviceStop(deviceID, procedure) }
      AudioDeviceDestroyIOProcID(deviceID, procedure)
    }
    if deviceID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(deviceID) }
    if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
  }

  private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress
  {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
  }

  @available(macOS 14.2, *)
  private static func processes(for target: PlaybackTapTarget) -> [AudioObjectID] {
    let system = AudioObjectID(kAudioObjectSystemObject)
    var listAddress = address(kAudioHardwarePropertyProcessObjectList)
    var byteCount: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &listAddress, 0, nil, &byteCount) == noErr,
      byteCount > 0
    else { return [] }
    var ids = [AudioObjectID](
      repeating: kAudioObjectUnknown, count: Int(byteCount) / MemoryLayout<AudioObjectID>.stride)
    let status = ids.withUnsafeMutableBytes { access in
      guard let storage = access.baseAddress else {
        return OSStatus(kAudioHardwareBadPropertySizeError)
      }
      return AudioObjectGetPropertyData(system, &listAddress, 0, nil, &byteCount, storage)
    }
    guard status == noErr else { return [] }
    return ids.filter { id in
      guard id != kAudioObjectUnknown else { return false }
      var pid: pid_t = 0
      var pidSize = UInt32(MemoryLayout<pid_t>.size)
      var pidAddress = address(kAudioProcessPropertyPID)
      if AudioObjectGetPropertyData(id, &pidAddress, 0, nil, &pidSize, &pid) == noErr,
        pid == target.pid
      {
        return true
      }
      var bundleAddress = address(kAudioProcessPropertyBundleID)
      var bundleSize = UInt32(MemoryLayout<CFString?>.size)
      var bundle: CFString?
      let bundleStatus = withUnsafeMutablePointer(to: &bundle) { pointer in
        AudioObjectGetPropertyData(id, &bundleAddress, 0, nil, &bundleSize, pointer)
      }
      guard bundleStatus == noErr, let bundle else { return false }
      let id = bundle as String
      return id == target.player.id || id.hasPrefix(target.player.id + ".")
    }
  }
}

enum PlaybackWaveMotion {
  static func phase(for track: Track, at date: Date) -> TimeInterval {
    track.playing ? date.timeIntervalSinceReferenceDate : 0
  }

  static func height(for bar: Int, phase: TimeInterval, levels: PlaybackLevels?, animated: Bool)
    -> Double
  {
    let index = Double(bar)
    let motion = animated ? (sin(phase * (5.2 + index * 0.36) - index * 1.35) + 1) / 2 : 0.36
    let strength = levels.map { max(0.18, $0.loudness * 0.75 + $0.peak * 0.25) } ?? 0.67
    let taper = 1 - abs(index - 2) * 0.10
    return (0.15 + strength * (0.28 + motion * 0.57)) * taper
  }
}

struct PlaybackWave: View {
  let track: Track
  let theme: AlbumTheme?
  let fallback: Color
  let meter: PlaybackMeter
  let reactive: Bool
  var paused = false
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  var body: some View {
    let animated = track.playing && !paused && !reducedMotion && !systemReducedMotion
    let colors = [theme?.secondary.color ?? fallback, theme?.primary.color ?? fallback]
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animated)) { context in
      let phase = PlaybackWaveMotion.phase(for: track, at: context.date)
      let levels = animated && reactive ? meter.levels : nil
      Canvas { graphics, size in
        let width = min(2.0, max(1.2, size.width / 10))
        let step = (size.width - width) / 4
        var bars = Path()
        for index in 0..<5 {
          let height =
            size.height
            * PlaybackWaveMotion.height(
              for: index, phase: phase, levels: levels, animated: animated)
          let x = step * Double(index)
          bars.addRoundedRect(
            in: CGRect(x: x, y: (size.height - height) / 2, width: width, height: height),
            cornerSize: CGSize(width: width / 2, height: width / 2))
        }
        graphics.fill(
          bars,
          with: .linearGradient(
            Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
