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
      target = next
      retryAfter = 0
    }
    guard let next, session == nil, time >= retryAfter, #available(macOS 14.2, *) else { return }
    retryAfter = time + 15
    session = PlaybackTap(target: next, meter: meter)
  }
}

