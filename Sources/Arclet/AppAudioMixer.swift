import CoreAudio
import Foundation
import Observation

struct AppAudioLevel: Equatable, Sendable {
  var percent = 100
  var muted = false

  var gain: Float { muted ? 0 : Float(percent) / 100 }
  var isDefault: Bool { percent == 100 && !muted }

  mutating func adjust(_ volume: Double) {
    guard volume.isFinite else { return }
    percent = Int((min(1, max(0, volume)) * 100).rounded())
    muted = false
  }
}

enum AppAudioStatus: Equatable, Sendable {
  case waiting, checking, mixed
  case issue(AppAudioIssue)
}

struct AppAudioRow: Identifiable, Equatable, Sendable {
  let app: AppAudioIdentity
  let status: AppAudioStatus?
  var id: String { app.id }
}

private struct AppAudioRequest: Sendable {
  let apps: [AppAudioIdentity]
  let output: AudioDeviceID
  let levels: [String: AppAudioLevel]
  let retry: Int
}

private struct AppAudioSnapshot: Equatable, Sendable {
  var rows: [AppAudioRow] = []
  var inventoryUnavailable = false
}

private protocol AppAudioBackend: Actor {
  func update(_ request: AppAudioRequest) -> AppAudioSnapshot
  func stop()
}

@MainActor @Observable
final class AppAudioMixer {
  @ObservationIgnored private let backend: (any AppAudioBackend)?
  @ObservationIgnored private var task: Task<Void, Never>?
  @ObservationIgnored private var queued = false
  @ObservationIgnored private var visible = false
  @ObservationIgnored private var output: AudioDeviceID = 0
  @ObservationIgnored private var apps: [AppAudioIdentity] = []
  @ObservationIgnored private var nextAppScan: TimeInterval = 0
  @ObservationIgnored private var retries = 0
  @ObservationIgnored private var stopped = false
  private var snapshot = AppAudioSnapshot()
  private(set) var levels: [String: AppAudioLevel] = [:]

  init() {
    if #available(macOS 15, *) { backend = AppAudioMixerEngine() } else { backend = nil }
  }

  var supported: Bool { backend != nil }
  var rows: [AppAudioRow] { snapshot.rows }
  var inventoryUnavailable: Bool { snapshot.inventoryUnavailable }

  func setVisible(_ visible: Bool, output: AudioDeviceID) {
    self.visible = visible
    if visible {
      nextAppScan = 0
      refresh(output: output)
    }
  }

  func refresh(output: AudioDeviceID) {
    guard visible || !levels.isEmpty else { return }
    self.output = output
    let now = ProcessInfo.processInfo.systemUptime
    if now >= nextAppScan {
      apps = AppAudioIdentity.running()
