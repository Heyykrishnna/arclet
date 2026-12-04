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
      let ids = Set(apps.map(\.id))
      if !levels.keys.allSatisfy(ids.contains) {
        levels = levels.filter { ids.contains($0.key) }
      }
      nextAppScan = now + 1.5
    }
    schedule()
  }

  func setVolume(_ value: Double, for id: String) {
    guard value.isFinite, rows.contains(where: { $0.id == id }) else { return }
    var level = levels[id] ?? AppAudioLevel()
    level.adjust(value)
    save(level, id: id)
  }

  func toggleMute(_ id: String) {
    guard rows.contains(where: { $0.id == id }) else { return }
    var level = levels[id] ?? AppAudioLevel()
    if level.percent == 0, !level.muted {
      level.percent = 100
    } else {
      level.muted.toggle()
    }
    save(level, id: id)
  }

  func reset(_ id: String) { save(AppAudioLevel(), id: id) }

  func resetAll() {
    levels = [:]
    schedule()
  }

  func retry() {
    retries += 1
    schedule()
  }

  func stop() {
    stopped = true
    task?.cancel()
    if let backend { Task { await backend.stop() } }
  }

  private func save(_ level: AppAudioLevel, id: String) {
    guard level != (levels[id] ?? AppAudioLevel()) else { return }
    levels[id] = level.isDefault ? nil : level
    schedule()
  }

  private func schedule() {
    guard !stopped, let backend else { return }
    guard task == nil else {
      queued = true
      return
    }
    let request = AppAudioRequest(apps: apps, output: output, levels: levels, retry: retries)
    task = Task { [weak self] in
      let result = await backend.update(request)
      guard let self, !Task.isCancelled else { return }
      if request.output == output, snapshot != result { snapshot = result }
      task = nil
      if queued {
        queued = false
        schedule()
      }
    }
  }
}

@available(macOS 15, *)
private actor AppAudioMixerEngine: AppAudioBackend {
  private struct Failure {
    let source: AppAudioSource
    let issue: AppAudioIssue
  }

  private var sources: [AppAudioSource] = []
  private var recent: [String: (source: AppAudioSource, seen: TimeInterval)] = [:]
  private var routes: [String: AppAudioRoute] = [:]
  private var failures: [String: Failure] = [:]
  private var nextScan: TimeInterval = 0
  private var currentOutput: AudioDeviceID = 0
  private var lastRetry = 0
  private var inventoryUnavailable = false

  func update(_ request: AppAudioRequest) -> AppAudioSnapshot {
    if request.output != currentOutput {
      stop()
      currentOutput = request.output
      nextScan = 0
    }
    if request.retry != lastRetry {
      failures.removeAll()
      lastRetry = request.retry
    }
    let now = ProcessInfo.processInfo.systemUptime
    if now >= nextScan {
      let scan = AppAudioInventory.scan(apps: request.apps, output: request.output)
      sources = scan ?? []
      inventoryUnavailable = scan == nil
      for source in sources { recent[source.id] = (source, now) }
      let live = Set(request.apps.map(\.id))
      recent = recent.filter { id, item in
        live.contains(id) && (now - item.seen <= 4 || request.levels[id] != nil)
      }
      nextScan = now + 1
    }

    let live = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
    for id in Array(routes.keys) where request.levels[id] == nil || live[id] != routes[id]?.source {
      routes.removeValue(forKey: id)?.stop()
    }
    failures = failures.filter { request.levels[$0.key] != nil && live[$0.key] == $0.value.source }

    let rows = recent.values.sorted { first, second in
      let order = first.source.app.name.localizedStandardCompare(second.source.app.name)
      return order == .orderedSame ? first.source.id < second.source.id : order == .orderedAscending
    }.map { item in
      let source = item.source
      let status: AppAudioStatus?
      if let level = request.levels[source.id] {
        if let current = live[source.id] {
          status = apply(level, to: current, output: request.output)
        } else {
          status = .waiting
        }
      } else {
        status = live[source.id]?.onDefaultOutput == false ? .issue(.output) : nil
      }
      return AppAudioRow(app: source.app, status: status)
    }
    return AppAudioSnapshot(rows: rows, inventoryUnavailable: inventoryUnavailable)
  }

  private func apply(_ level: AppAudioLevel, to source: AppAudioSource, output: AudioDeviceID)
    -> AppAudioStatus
  {
    if let failure = failures[source.id] { return .issue(failure.issue) }
    do {
      let route: AppAudioRoute
      if let existing = routes[source.id] {
        route = existing
      } else {
        route = try AppAudioRoute(source: source, output: output)
        routes[source.id] = route
      }
      return try route.update(gain: level.gain, now: DispatchTime.now().uptimeNanoseconds)
        ? .mixed : .checking
    } catch {
      routes.removeValue(forKey: source.id)?.stop()
      let issue = (error as? AppAudioIssue) ?? .interrupted
      failures[source.id] = Failure(source: source, issue: issue)
      return .issue(issue)
    }
  }

  func stop() {
    for route in routes.values { route.stop() }
    routes.removeAll()
    failures.removeAll()
  }
}
