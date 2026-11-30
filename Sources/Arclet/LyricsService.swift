import AppKit
import CryptoKit
import Observation
import UniformTypeIdentifiers

enum LyricsSource: String, Equatable, Sendable {
  case catalog = "LRCLIB"
  case player = "Apple Music"
  case imported = "Imported"
}

enum LyricsState: Equatable, Sendable {
  case idle
  case loading
  case synced([LyricLine], LyricsSource)
  case plain(String, LyricsSource)
  case instrumental
  case unavailable
  case offline
}

struct LyricsTrack: Equatable, Sendable {
  let title: String
  let artist: String
  let album: String
  let duration: Double

  init(title: String, artist: String, album: String, duration: Double) {
    self.title = title
    self.artist = artist
    self.album = album
    self.duration = duration
  }

  init(_ track: Track) {
    self.init(
      title: track.title, artist: track.artist, album: track.album, duration: track.duration)
  }

  var canLookUp: Bool {
    !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

