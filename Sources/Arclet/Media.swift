import AppKit
import Observation

enum Player: String, CaseIterable, Identifiable, Sendable {
  case music = "Apple Music"
  case spotify = "Spotify"

  var id: String { self == .music ? "com.apple.Music" : "com.spotify.client" }

  var scriptTarget: String {
    self == .music ? #""/System/Applications/Music.app""# : #"id "com.spotify.client""#
  }

  var artworkProperty: String {
    self == .spotify ? "artwork url of current track" : "persistent ID of current track"
  }
}

struct Track: Equatable, Sendable {
  let title: String
  let artist: String
  let album: String
  let player: Player
  let playing: Bool
  let position: Double
  let duration: Double
  let artworkReference: String
  let sampledAt: Date

  var signature: String { [player.id, artist, title, album].joined(separator: "\u{1f}") }

  func seeking(to requested: Double, at date: Date) -> Track {
    let seconds = requested.isFinite ? max(0, requested) : position
    return Track(
      title: title, artist: artist, album: album, player: player, playing: playing,
      position: duration > 0 ? min(duration, seconds) : seconds,
      duration: duration, artworkReference: artworkReference, sampledAt: date)
  }

  func elapsed(at date: Date) -> Double {
    let elapsed = position + (playing ? max(0, date.timeIntervalSince(sampledAt)) : 0)
    return duration > 0 ? min(duration, elapsed) : elapsed
  }
}

enum MediaAction: Sendable {
  case previous, toggle, next
  case seek(Double)

  var script: String {
    switch self {
    case .previous: "previous track"
    case .toggle: "playpause"
    case .next: "next track"
    case .seek(let time): "set player position to \(max(0, time.isFinite ? time : 0))"
    }
  }
}

private struct ScriptFailure: Error, Sendable {
  var permissionDenied: Bool
}

private actor MusicScripts {
  func metadata(_ player: Player) throws -> Track? {
    let script = """
      with timeout of 4 seconds
        tell application \(player.scriptTarget)
          if player state is stopped then return ""
          set artistText to ""
          set albumText to ""
          set artText to ""
          try
            set artistText to artist of current track as text
          end try
          try
            set albumText to album of current track as text
          end try
          try
            set artText to \(player.artworkProperty) as text
          end try
          set fieldSeparator to character id 31
          return (name of current track as text) & fieldSeparator & artistText & fieldSeparator & albumText & fieldSeparator & (player state as text) & fieldSeparator & (player position as text) & fieldSeparator & (duration of current track as text) & fieldSeparator & artText
        end tell
      end timeout
      """
    let result = try run(script)
    guard !result.isEmpty else { return nil }
    let fields = result.components(separatedBy: "\u{1f}")
    guard fields.count == 7 else { return nil }
    let position = Double(fields[4].replacingOccurrences(of: ",", with: ".")) ?? 0
    let duration = Double(fields[5].replacingOccurrences(of: ",", with: ".")) ?? 0
    return Track(
      title: fields[0], artist: fields[1], album: fields[2], player: player,
      playing: fields[3] == "playing",
      position: min(604_800, max(0, position.isFinite ? position : 0)),
      duration: min(
        604_800, max(0, duration.isFinite ? duration / (player == .spotify ? 1_000 : 1) : 0)),
      artworkReference: fields[6], sampledAt: Date()
    )
  }

  func perform(_ action: MediaAction, on player: Player) throws {
    _ = try run(
      """
      with timeout of 4 seconds
        tell application \(player.scriptTarget) to \(action.script)
      end timeout
      """)
  }

  func musicLyrics(matching track: Track) throws -> String {
    try run(
      """
      on run argv
        with timeout of 3 seconds
          tell application "/System/Applications/Music.app"
            if player state is stopped then return ""
            try
              if (name of current track as text) is not (item 1 of argv) then return ""
              if (artist of current track as text) is not (item 2 of argv) then return ""
              if (item 3 of argv) is not "" and (persistent ID of current track as text) is not (item 3 of argv) then return ""
              return lyrics of current track as text
            on error
              return ""
            end try
          end tell
        end timeout
      end run
      """, arguments: [track.title, track.artist, track.artworkReference]
    )
  }

  func musicArtwork(matching track: Track) throws -> Data? {
    let target = FileManager.default.temporaryDirectory.appendingPathComponent(
      "arclet-art-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: target) }
    let script = """
      on run argv
        with timeout of 4 seconds
          tell application "/System/Applications/Music.app"
            if player state is stopped then return ""
            if (name of current track as text) is not (item 2 of argv) then return ""
            if (item 3 of argv) is not "" and (persistent ID of current track as text) is not (item 3 of argv) then return ""
            set artworkBytes to raw data of artwork 1 of current track
          end tell
          set outputFile to open for access (POSIX file (item 1 of argv)) with write permission
          try
            write artworkBytes to outputFile
          on error errorMessage number errorNumber
            close access outputFile
            error errorMessage number errorNumber
          end try
          close access outputFile
        end timeout
      end run
      """
    _ = try run(script, arguments: [target.path, track.title, track.artworkReference])
    let size = try target.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard (1...8_000_000).contains(size) else { return nil }
    return try Data(contentsOf: target)
  }

  private func run(_ script: String, arguments: [String] = []) throws -> String {
    let pid = Process()
    let stdout = Pipe()
    let stderr = Pipe()
    pid.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    pid.arguments = ["-e", script, "--"] + arguments
    pid.standardOutput = stdout
    pid.standardError = stderr
    try pid.run()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    let errors = stderr.fileHandleForReading.readDataToEndOfFile()
    pid.waitUntilExit()
    guard pid.terminationStatus == 0 else {
      let message = String(decoding: errors, as: UTF8.self)
      throw ScriptFailure(permissionDenied: message.contains("-1743"))
    }
    var value = String(decoding: output, as: UTF8.self)
    if value.last == "\n" { value.removeLast() }
    return value
  }
}

@MainActor
@Observable
final class MediaController {
  private let scripts = MusicScripts()
  private let defaults: UserDefaults
  private var connected: Set<String>
  private var denied: Set<String> = []
  private var lastTrackSignature: String?
  private var artworkTask: Task<Void, Never>?
  private var refreshTask: Task<Void, Never>?
  private var actionPending = false
  private var performingSeek = false
  private var queuedSeek: Double?
  private var playbackRevision = 0

  var track: Track?
  private(set) var artwork: NSImage?
  private(set) var albumTheme: AlbumTheme?
  let meter = PlaybackMeter()
  let lyricController: LyricsController
  var message: String?
  var runningPlayers: [Player] = []
  var chosenPlayer: Player?
  var hasConnection: Bool { !connected.isEmpty }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    lyricController = LyricsController(defaults: defaults)
    connected = Set(defaults.stringArray(forKey: "connectedPlayers") ?? [])
  }

  func isConnected(_ player: Player) -> Bool { connected.contains(player.id) }

  func connect(_ player: Player) {
    connected.insert(player.id)
    denied.remove(player.id)
    defaults.set(Array(connected), forKey: "connectedPlayers")
    chosenPlayer = player
    message = nil
    if !NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == player.id })
    {
      open(player)
    }
    refresh()
  }

  func open(_ player: Player) {
    guard let location = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.id)
    else {
      message = "\(player.rawValue) is not installed."
      return
    }
    NSWorkspace.shared.openApplication(at: location, configuration: .init()) {
      [weak self] _, error in
      let failed = error != nil
      Task { @MainActor in
        if failed { self?.message = "Could not open \(player.rawValue)." } else { self?.refresh() }
      }
    }
  }

  func refresh() {
    guard refreshTask == nil, !actionPending else { return }
    let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    let running = Player.allCases.filter { runningIDs.contains($0.id) }
    if runningPlayers != running { runningPlayers = running }
    let sources = running.filter { isConnected($0) && !denied.contains($0.id) }
    guard !sources.isEmpty else {
      update(nil)
      return
    }

    let revision = playbackRevision
    refreshTask = Task { [weak self] in
      guard let self else { return }
      defer {
        refreshTask = nil
        if revision != playbackRevision, !actionPending { refresh() }
      }
      var tracks: [Track] = []
      for player in sources {
        do {
          if let track = try await scripts.metadata(player) { tracks.append(track) }
        } catch {
          if let failure = error as? ScriptFailure, failure.permissionDenied {
            denied.insert(player.id)
            message =
              "Allow \(player.rawValue) in System Settings → Privacy & Security → Automation."
          } else if chosenPlayer == player {
            message = "Arclet could not read \(player.rawValue) playback."
          }
        }
      }
      guard revision == playbackRevision else { return }
      let selected =
        tracks.first { $0.player == chosenPlayer && $0.playing }
        ?? tracks.first(where: \.playing) ?? tracks.first { $0.player == chosenPlayer }
        ?? tracks.first
      if let selected, denied.isEmpty {
        message = nil
        update(selected)
      } else {
        update(selected)
      }
    }
  }

  func action(_ action: MediaAction) {
    guard let current = track else { return }
    let command: MediaAction
    if case .seek(let position) = action {
      if actionPending && !performingSeek { return }
      let updated = current.seeking(to: position, at: Date())
      track = updated
      if actionPending {
        queuedSeek = updated.position
        return
      }
      command = .seek(updated.position)
      performingSeek = true
    } else {
      guard !actionPending else { return }
      command = action
    }

    playbackRevision += 1
    actionPending = true
    Task { [weak self] in
      guard let self else { return }
      defer {
        actionPending = false
        performingSeek = false
        queuedSeek = nil
        refresh()
      }
      var next: MediaAction? = command
      while let currentCommand = next {
        do {
          try await scripts.perform(currentCommand, on: current.player)
        } catch {
          message = "The playback command could not be sent to \(current.player.rawValue)."
        }
        next = queuedSeek.map(MediaAction.seek)
        queuedSeek = nil
      }
    }
  }

  private func update(_ newTrack: Track?) {
    track = newTrack
    let key = newTrack?.signature
    guard key != lastTrackSignature else { return }
    lastTrackSignature = key
    artworkTask?.cancel()
    artwork = nil
    albumTheme = nil
    if let newTrack, newTrack.player == .music {
      let scripts = scripts
      lyricController.select(newTrack) {
        try? await scripts.musicLyrics(matching: newTrack)
      }
    } else {
      lyricController.select(newTrack)
    }
    guard let newTrack, let key else { return }
    artworkTask = Task { [weak self] in
      guard let self else { return }
      let data: Data?
      if newTrack.player == .music {
        data = try? await scripts.musicArtwork(matching: newTrack)
      } else if let url = URL(string: newTrack.artworkReference),
        url.scheme == "https", let host = url.host,
        host == "i.scdn.co" || host.hasSuffix(".spotifycdn.com")
      {
        if let (received, response) = try? await URLSession.shared.data(from: url),
          let status = response as? HTTPURLResponse, status.statusCode == 200,
          received.count <= 8_000_000
        {
          data = received
        } else {
          data = nil
        }
      } else {
        data = nil
      }
      guard !Task.isCancelled, track?.signature == key, let data else { return }
      let theme = await Task.detached(priority: .utility) { AlbumTheme.sample(data) }.value
      guard !Task.isCancelled, track?.signature == key else { return }
      artwork = NSImage(data: data)
      albumTheme = theme
    }
  }

}
