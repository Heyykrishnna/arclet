import Foundation
import Testing

@testable import Arclet

@Test
func lyricsKeepLiteralTimestampsAndGroupSimultaneousLines() {
  let lines = Lyrics.parse(
    """
    [OFFSET:+250]
    [00:03.10]First voice [00:52]
    [00:03.10]Second voice
    [00:04.50]Next line
    """)

  #expect(lines.map(\.text) == ["First voice [00:52]\nSecond voice", "Next line"])
  #expect(Lyrics.activeIndex(in: lines, at: 3.34) == nil)
  #expect(Lyrics.activeIndex(in: lines, at: 3.35) == 0)
  #expect(Lyrics.activeIndex(in: lines, at: 4.75) == 1)
  #expect(Lyrics.parse("\u{feff}[00:02]First line").first?.time == 2)
}

@Test
func enhancedLyricsKeepWordTimingAcrossRepeatedCuesAndSeeks() throws {
  let lines = Lyrics.parse(
    """
    [offset:-100]
    [00:02.00][00:09.00]<00:02.00>Under <00:02.55>the <00:02.80>lights<00:03.40>
    [00:12]Next line
    """)
  #expect(lines.map(\.text) == ["Under the lights", "Under the lights", "Next line"])
  let repeated = try #require(lines.dropFirst().first)
  #expect(repeated.segments.map(\.text) == ["Under ", "the ", "lights"])
  let wordTime = try #require(repeated.segments[1].time)
  #expect(abs(wordTime - 9.45) < Lyrics.timeTolerance)
  let finalSegment = try #require(repeated.segments.last)
  let endTime = try #require(finalSegment.endTime)
  #expect(abs(endTime - 10.3) < Lyrics.timeTolerance)
  #expect(finalSegment.revealProgress(at: 9.6) == 0)
  #expect(abs(finalSegment.revealProgress(at: 10) - 0.5) < Lyrics.timeTolerance)
  #expect(finalSegment.revealProgress(at: 10.3) == 1)

  #expect(Lyrics.activeIndex(in: lines, at: repeated.time) == 1)
  #expect(Lyrics.activeIndex(in: lines, at: repeated.time - 0.01) == 0)
}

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

@Test
func catalogFallbackSelectsTheMatchingVersionAndRejectsWrongDurations() async throws {
  let song = LyricsTrack(title: "Moon Track", artist: "Studio A", album: "Sessions", duration: 160)
  let catalog = LyricsCatalog { request in
    if request.url?.path == "/api/get" { return .init(data: Data(), status: 404) }
    return .init(
      data: Data(
        #"""
        [
          {"trackName":"Moon Track","artistName":"Studio A","albumName":"Live","duration":160,"syncedLyrics":"[00:12]Different album"},
          {"trackName":"Moon Track","artistName":"Studio A","albumName":"Sessions","duration":201,"syncedLyrics":"[00:12]Different cut"},
          {"trackName":"Moon Track","artistName":"Studio A","albumName":"Sessions","duration":161,"syncedLyrics":"[00:12]Correct version"}
        ]
        """#.utf8
      ), status: 200
    )
  }

  let result = try await catalog.lookup(song)
  #expect(result == .synced([LyricLine(id: 0, time: 12, text: "Correct version")], .catalog))
}

@Test
func rateLimitBackoffPreventsFurtherRequests() async {
  let counter = RequestCounter()
  let song = LyricsTrack(title: "Moon Track", artist: "Studio A", album: "", duration: 160)
  let catalog = LyricsCatalog { _ in
    await counter.add()
    return .init(data: Data(), status: 429, retryAfter: 30)
  }
  await #expect(throws: LyricsCatalog.CatalogError.throttled) { try await catalog.lookup(song) }
  await #expect(throws: LyricsCatalog.CatalogError.throttled) { try await catalog.lookup(song) }
  let count = await counter.count
  #expect(count == 1)
}

@Test
func notchMorphKeepsDimensionsAndFadesWithinTheirBounds() {
  let closed = NotchPhase(progress: -0.03)
  let middle = NotchPhase(progress: 0.50)
  let open = NotchPhase(progress: 1.05)
  #expect(closed.width(from: 266, to: 650) == 266)
  #expect(middle.width(from: 266, to: 650) > 458)
  #expect(open.width(from: 266, to: 650) == 650)
  #expect(closed.height(from: 32, to: 310) == 32)
  #expect(middle.height(from: 32, to: 310) < 171)
  #expect(open.height(from: 32, to: 310) == 310)
  #expect(closed.chipOpacity == 1 && closed.panelOpacity == 0)
  #expect(middle.chipOpacity == 0 && (0.5...0.7).contains(middle.panelOpacity))
  #expect(open.chipOpacity == 0 && open.panelOpacity == 1)
}

private actor RequestCounter {
  private(set) var count = 0
  func add() { count += 1 }
}

@Test
func lyricTransitionsUsePlayerRateAfterSeekAndStopAtDuration() {
  let sampledAt = Date(timeIntervalSinceReferenceDate: 1_000)
  let track = Track(
    title: "Test", artist: "", album: "", player: .chrome, playing: true,
    position: 4, duration: 15, artworkReference: "", sampledAt: sampledAt, playbackRate: 2)
  let lines = [
    LyricLine(id: 0, time: 1, text: "Earlier"),
    LyricLine(
      id: 1, time: 8, text: "First second",
      segments: [LyricSegment(time: 8, text: "First"), LyricSegment(time: 10, text: " second")]),
    LyricLine(id: 2, time: 14, text: "Next"),
    LyricLine(id: 3, time: 16, text: "Beyond track duration"),
  ]
  let now = sampledAt.addingTimeInterval(2)
  #expect(
    Lyrics.transitionDates(in: lines, for: track, after: now) == [
      sampledAt.addingTimeInterval(2.14), sampledAt.addingTimeInterval(3),
      sampledAt.addingTimeInterval(3.14), sampledAt.addingTimeInterval(5),
    ])
  let seek = track.seeking(to: 13, at: now)
  #expect(Lyrics.transitionDates(in: lines, for: seek, after: now) == [now.addingTimeInterval(0.5)])
  #expect(
    Lyrics.transitionDates(in: lines, for: track.settingPlayback(false, at: now), after: now)
      .isEmpty)
}
