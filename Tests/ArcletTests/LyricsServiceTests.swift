import Foundation
import Testing

@testable import Arclet

@Test
func exactLyricsLookupEncodesMetadataAndSynchronizesTheCorrectLines() async throws {
  let song = LyricsTrack(
    title: "Night & Day", artist: "Sören + Co", album: "At Home", duration: 183.4)
  let catalog = LyricsCatalog { request in
    let url = try #require(request.url)
    let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    #expect(url.host == "lrclib.net")
    #expect(url.path == "/api/get")
    #expect(url.absoluteString.contains("%2B"))
    #expect(request.value(forHTTPHeaderField: "User-Agent")?.hasPrefix("Arclet/1.1") == true)
    #expect(query?.first { $0.name == "track_name" }?.value == "Night & Day")
    #expect(query?.first { $0.name == "artist_name" }?.value == "Sören + Co")
    #expect(query?.first { $0.name == "album_name" }?.value == "At Home")
    #expect(query?.first { $0.name == "duration" }?.value == "183")
    return .init(
      data: Data(
        #"{"trackName":"Night & Day","artistName":"Soren + Co","albumName":"At Home","duration":183,"syncedLyrics":"[00:03.00]Windows in the rain\n[00:09.20]A light in every frame"}"#
          .utf8
      ), status: 200
    )
  }

  guard case .synced(let lines, let source) = try await catalog.lookup(song) else {
    Issue.record("Expected synchronized catalog lyrics")
    return
  }
  #expect(source == .catalog)
  #expect(Lyrics.activeIndex(in: lines, at: 0) == nil)
  #expect(Lyrics.activeIndex(in: lines, at: 3) == 0)
  #expect(Lyrics.activeIndex(in: lines, at: 9.22) == 1)
  #expect(Lyrics.activeIndex(in: lines, at: 5) == 0)
}

