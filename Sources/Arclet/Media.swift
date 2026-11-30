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

