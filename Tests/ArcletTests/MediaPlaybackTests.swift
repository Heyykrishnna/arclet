import AVFoundation
import Foundation
import Testing

@testable import Arclet

@Test
func playbackClockKeepsItsAnchorThroughJitterAndAdoptsDiscontinuities() {
  let sampledAt = Date(timeIntervalSinceReferenceDate: 1_000)
  let anchor = Track(
    title: "Test", artist: "Studio", album: "", player: .chrome, playing: true,
    position: 20, duration: 180, artworkReference: "", sampledAt: sampledAt,
    tabWindowIndex: 1, tabIndex: 1, playbackRate: 1.5)
  let updatedAt = sampledAt.addingTimeInterval(2)
  let jitter = anchor.sampled(playing: true, position: 22.91, at: updatedAt)
  let seek = anchor.sampled(playing: true, position: 86, at: updatedAt)
  let pause = anchor.sampled(playing: false, position: 23, at: updatedAt)
  var otherTab = jitter
  otherTab.tabIndex = 2
  var newRate = jitter
  newRate.playbackRate = 2

  #expect(jitter.stabilizingClock(from: anchor) == anchor)
  #expect(seek.stabilizingClock(from: anchor) == seek)
  #expect(pause.stabilizingClock(from: anchor) == pause)
  #expect(otherTab.stabilizingClock(from: anchor) == otherTab)
  #expect(newRate.stabilizingClock(from: anchor) == newRate)
}

@Test @MainActor
func mediaSourceDetectionStartsOnRefreshInsteadOfDuringInitialization() throws {
  let suite = "arclet-media-initialization-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  var scans = 0
  let controller = MediaController(
    defaults: defaults,
    runningSources: {
      scans += 1
      return []
    })

  #expect(scans == 0)
  controller.refresh()
  #expect(scans == 1)
  controller.autoDetectBrowsers = false
  #expect(scans == 2)
}

@Test @MainActor
func switchingToIdleAppleMusicEndsChromeControlImmediately() async throws {
  let suite = "arclet-source-switch-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let chrome = Track(
    title: "Video", artist: "Artist", album: "", player: .chrome, playing: true,
    position: 20, duration: 180, artworkReference: "", sampledAt: Date())
  let controller = MediaController(
    defaults: defaults, runningSources: { [.music, .chrome] },
    readSource: { player, _ in player == .chrome ? chrome : nil }
  )
  controller.track = chrome

  controller.connect(.music)
  #expect(controller.chosenPlayer == .music)
  #expect(controller.isSwitchingSource)
  #expect(controller.track == nil)
  try await waitForPlayback { !controller.isSwitchingSource }
  #expect(controller.track == nil)
}

@Test @MainActor
func switchingSourceDoesNotWaitForThePreviousPlayersLookup() async throws {
  let suite = "arclet-source-cancellation-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let chrome = Track(
    title: "Video", artist: "Artist", album: "", player: .chrome, playing: true,
    position: 20, duration: 180, artworkReference: "", sampledAt: Date())
  let probe = SourceSwitchProbe(chrome: chrome)
  let controller = MediaController(
    defaults: defaults, runningSources: { [.music, .chrome] },
    readSource: { player, _ in await probe.read(player) })

  controller.connect(.chrome)
  try await waitForPlayback { await probe.reads == [.chrome] }
  controller.connect(.music)
  try await waitForPlayback { !controller.isSwitchingSource }
  #expect(await probe.reads == [.chrome, .music])
  #expect(controller.chosenPlayer == .music && controller.track == nil)
  await probe.releaseChrome()
  controller.useAutomaticSource()
  try await waitForPlayback { controller.track?.player == .chrome }
  #expect(controller.chosenPlayer == nil)
}

@Test
func browserPermissionWarningsRequireTheBrowsersActualSettingError() {
  let disabled = ScriptFailure.fromDiagnostic(
    "execution error: Executing JavaScript through AppleScript is turned off. (-1)")
  let scriptError = ScriptFailure.fromDiagnostic(
    "execution error: JavaScript returned a value that could not be converted. (-1700)")
  let macOSDenied = ScriptFailure.fromDiagnostic(
    "execution error: Not authorized to send Apple events to Google Chrome. (-1743)")
  #expect(disabled.javascriptDisabled)
  #expect(!scriptError.javascriptDisabled)
  #expect(macOSDenied.permissionDenied && !macOSDenied.javascriptDisabled)
}

@Test
func aPlayerCanConfirmPauseWithoutAnAvailablePosition() {
  let sample = PlaybackSample.parse("paused\u{1f}")
  #expect(sample?.playing == false)
  #expect(sample?.position == nil)
  #expect(sample != nil)
}

@Test @MainActor
func appleMusicPauseKeepsThePlaybackClockWhenPositionIsUnavailable() async throws {
  let suite = "arclet-music-position-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(false, forKey: "autoDetectBrowsers")
  let controller = MediaController(
    defaults: defaults,
    sendCommand: { _, _ in
      PlaybackSample.parse("paused\u{1f}")
    })
  let started = Date()
  controller.track = Track(
    title: "Song", artist: "Artist", album: "", player: .music, playing: true,
    position: 80, duration: 180, artworkReference: "", sampledAt: started)

  controller.togglePlayback()
  try await waitForPlayback { controller.canSkipTracks }
  let paused = try #require(controller.track)
  #expect(!paused.playing)
  #expect(paused.position >= 80)
  #expect(paused.position <= 80 + paused.sampledAt.timeIntervalSince(started))
  #expect(paused.elapsed(at: paused.sampledAt.addingTimeInterval(5)) == paused.position)
  #expect(controller.message == nil)
}

@Test @MainActor
func aSelectedPausedAppleMusicTrackStaysSelectedWhileChromePlays() {
  let date = Date()
  let music = Track(
    title: "Song", artist: "Artist", album: "", player: .music, playing: false,
    position: 80, duration: 180, artworkReference: "", sampledAt: date)
  let chrome = Track(
    title: "Video", artist: "Artist", album: "", player: .chrome, playing: true,
    position: 20, duration: 180, artworkReference: "", sampledAt: date)
  #expect(
    MediaController.preferredTrack(in: [chrome, music], chosen: .music, retaining: nil) == music)
  #expect(
    MediaController.preferredTrack(in: [chrome, music], chosen: nil, retaining: nil) == chrome)
}

@Test @MainActor
func knownChromeSetupDoesNotPretendPlaybackChanged() throws {
  let suite = "arclet-chrome-setup-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(false, forKey: "autoDetectBrowsers")
  let controller = MediaController(defaults: defaults, sendCommand: { _, _ in nil })
  controller.track = Track(
    title: "Video", artist: "Artist", album: "", player: .chrome, playing: false,
    position: 20, duration: 180, artworkReference: "", sampledAt: Date(),
    needsBrowserSetup: true)

  #expect(controller.browserSetupPlayer == .chrome)
  #expect(controller.message?.contains("View → Developer") == true)
  controller.togglePlayback()
  #expect(controller.track?.playing == false)
}

@Test @MainActor
func pauseAndResumeUpdateBeforeThePlayerReplies() throws {
  let suite = "arclet-playback-feedback-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(false, forKey: "autoDetectBrowsers")
  let controller = MediaController(defaults: defaults, sendCommand: { _, _ in nil })
  let original = Track(
    title: "Playback fixture", artist: "Artist", album: "", player: .music, playing: true,
    position: 50, duration: 180, artworkReference: "", sampledAt: Date())
  controller.track = original

  controller.togglePlayback()
  let paused = try #require(controller.track)
  #expect(!paused.playing)
  #expect(paused.elapsed(at: paused.sampledAt.addingTimeInterval(2)) == paused.position)

  controller.togglePlayback()
  let resumed = try #require(controller.track)
  #expect(resumed.playing)
  #expect(resumed.elapsed(at: resumed.sampledAt.addingTimeInterval(2)) == resumed.position + 2)
}

@Test @MainActor
func aResumePressedDuringPauseIsSentWhenThePlayerIsReady() async throws {
  let suite = "arclet-playback-queue-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(false, forKey: "autoDetectBrowsers")
  let probe = PlaybackCommandProbe()
  let controller = MediaController(
    defaults: defaults,
    sendCommand: { action, _ in
      await probe.send(action)
    })
  controller.track = Track(
    title: "Playback fixture", artist: "Artist", album: "", player: .music, playing: true,
    position: 50, duration: 180, artworkReference: "", sampledAt: Date())

  controller.togglePlayback()
  try await waitForPlayback { await probe.commands.count == 1 }
  controller.togglePlayback()
  #expect(controller.track?.playing == true)
  #expect(await probe.commands == [.setPlaying(false)])

  await probe.releaseFirstCommand()
  try await waitForPlayback { controller.canSkipTracks }
  #expect(await probe.commands == [.setPlaying(false), .setPlaying(true)])
  #expect(controller.track?.playing == true)
  #expect(controller.track?.position == 50.5)
}

@Test @MainActor
func rejectedResumeRestoresTheReportedPauseAndPosition() async throws {
  let suite = "arclet-playback-rejected-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(false, forKey: "autoDetectBrowsers")
  let controller = MediaController(
    defaults: defaults,
    sendCommand: { _, _ in
      PlaybackSample.parse("paused\u{1f}52,25")
    })
  controller.track = Track(
    title: "Playback fixture", artist: "Artist", album: "", player: .music, playing: false,
    position: 50, duration: 180, artworkReference: "", sampledAt: Date())

  controller.togglePlayback()
  #expect(controller.track?.playing == true)
  try await waitForPlayback { controller.canSkipTracks }
  #expect(controller.track?.playing == false)
  #expect(controller.track?.position == 52.25)
  #expect(controller.message == "Apple Music did not resume playback.")
}

@Test
func pausedBrowserMediaIsRetainedOnlyForTheControlledSource() throws {
  let url = try #require(URL(string: "https://video.example/one"))
  let browserSample = try #require(
    BrowserJSMetadata.parse(
      ["A video", "", "", "0", "32.75", "80", "", "", "1"].joined(separator: "\u{1f}")))
  #expect(
    BrowserMediaSite.buildTrack(
      rawTitle: "A video", url: url, player: .chrome, jsMetadata: browserSample,
      audioActive: false, windowIndex: 1, tabIndex: 2) == nil)
  let retained = try #require(
    BrowserMediaSite.buildTrack(
      rawTitle: "A video", url: url, player: .chrome, jsMetadata: browserSample,
      audioActive: false, windowIndex: 1, tabIndex: 2, retainPaused: true))
  #expect(!retained.playing)
  #expect(retained.position == 32.75)
}

@MainActor
private func waitForPlayback(_ condition: @MainActor () async -> Bool) async throws {
  let deadline = ContinuousClock.now + .seconds(5)
  while !(await condition()) {
    guard ContinuousClock.now < deadline else {
      Issue.record("Timed out waiting for the playback command")
      return
    }
    try await Task.sleep(for: .milliseconds(5))
  }
}

private actor PlaybackCommandProbe {
  private(set) var commands: [MediaAction] = []
  private var firstReply: CheckedContinuation<Void, Never>?

  func send(_ action: MediaAction) async -> PlaybackSample? {
    commands.append(action)
    if commands.count == 1 {
      await withCheckedContinuation { firstReply = $0 }
    }
    guard case .setPlaying(let playing) = action else { return nil }
    return PlaybackSample(playing: playing, position: 50.5, date: Date())
  }

  func releaseFirstCommand() {
    firstReply?.resume()
    firstReply = nil
  }
}

private actor SourceSwitchProbe {
  let chrome: Track
  private(set) var reads: [Player] = []
  private var firstChrome: CheckedContinuation<Void, Never>?

  init(chrome: Track) { self.chrome = chrome }

  func read(_ player: Player) async -> Track? {
    reads.append(player)
    if reads == [.chrome] {
      await withCheckedContinuation { firstChrome = $0 }
    }
    return player == .chrome ? chrome : nil
  }

  func releaseChrome() {
    firstChrome?.resume()
    firstChrome = nil
  }
}

@Test
func playbackWaveMovesWithoutAPlaybackClockAndHoldsWhenPaused() {
  let now = Date(timeIntervalSinceReferenceDate: 10_000)
  let later = now.addingTimeInterval(0.12)
  let browser = Track(
    title: "Browser", artist: "", album: "", player: .chrome, playing: true,
    position: 0, duration: 0, artworkReference: "", sampledAt: now, playbackRate: nil)
  #expect(browser.elapsed(at: now) == browser.elapsed(at: later))
  #expect(
    PlaybackWaveMotion.phase(for: browser, at: now)
      != PlaybackWaveMotion.phase(for: browser, at: later))

  let paused = browser.settingPlayback(false, at: now)
  #expect(
    PlaybackWaveMotion.phase(for: paused, at: now)
      == PlaybackWaveMotion.phase(for: paused, at: later))
}

@Test
func waveformBarsChangeWithTimeAndLevelsButRestWithMotionDisabled() {
  let first = PlaybackWaveMotion.height(for: 2, phase: 0, levels: nil, animated: true)
  let next = PlaybackWaveMotion.height(for: 2, phase: 0.12, levels: nil, animated: true)
  let loud = PlaybackWaveMotion.height(
    for: 2, phase: 0.12, levels: PlaybackLevels(loudness: 1, peak: 1, sampledAt: 0),
    animated: true)
  let resting = PlaybackWaveMotion.height(for: 2, phase: 0, levels: nil, animated: false)
  #expect(first != next)
  #expect(loud > next)
  #expect(resting == PlaybackWaveMotion.height(for: 2, phase: 100, levels: nil, animated: false))
}

@Test
func browserSupportsLocalVideoFilesEvenWhenPaused() throws {
  let fileURL = URL(fileURLWithPath: "/Users/example/Movies/Blade Runner 2049.mkv")
  #expect(BrowserMediaSite.isSupportedBrowserURL(fileURL))
  #expect(!BrowserMediaSite.isSupportedWebURL(fileURL))
  #expect(BrowserMediaSite.isKnownMediaPage(url: fileURL))
  #expect(BrowserMediaSite.siteName(for: fileURL) == "Local File")
  #expect(BrowserMediaSite.artworkURL(for: fileURL, jsArtwork: nil) == fileURL)

  let jsPaused = try #require(
    BrowserJSMetadata.parse(
      ["Blade Runner 2049.mkv", "", "", "0", "142.5", "3600", "", "", "1"].joined(
        separator: "\u{1f}")))
  let track = try #require(
    BrowserMediaSite.buildTrack(
      rawTitle: "Blade Runner 2049.mkv", url: fileURL, player: .chrome, jsMetadata: jsPaused,
      audioActive: false, windowIndex: 1, tabIndex: 1))
  #expect(track.title == "Blade Runner 2049")
  #expect(track.siteName == "Local File")
  #expect(!track.playing)
  #expect(track.position == 142.5)
  #expect(track.duration == 3600)
}

@Test
func quickTimeAndVLCOutputsParseWithAccurateSyncAndRates() {
  let sampledAt = Date(timeIntervalSinceReferenceDate: 20_000)
  let qtRaw = [
    "Sample Movie.mov", "/Users/example/Movies/Sample Movie.mov", "true", "48.25", "180.0", "1.5",
  ].joined(separator: "\u{1f}")
  let qt = LocalMediaParser.parseQuickTime(qtRaw, now: sampledAt)
  #expect(qt?.player == .quickTime)
  #expect(qt?.title == "Sample Movie")
  #expect(qt?.artist == "Movies")
  #expect(qt?.playing == true)
  #expect(qt?.position == 48.25)
  #expect(qt?.duration == 180.0)
  #expect(qt?.playbackRate == 1.5)
  #expect(qt?.elapsed(at: sampledAt.addingTimeInterval(4)) == 54.25)

  let vlcRaw = [
    "Episode 03.mkv - VLC media player", "/Users/example/Shows/Episode 03.mkv", "false", "90",
    "1500",
  ].joined(separator: "\u{1f}")
  let vlc = LocalMediaParser.parseVLC(vlcRaw, now: sampledAt)
  #expect(vlc?.player == .vlc)
  #expect(vlc?.title == "Episode 03")
  #expect(vlc?.playing == false)
  #expect(vlc?.position == 90)
  #expect(vlc?.elapsed(at: sampledAt.addingTimeInterval(10)) == 90)
}

@Test
func audioActiveLocalPlayerTracksElapsedTimeAndRetainsPausedPosition() {
  let fileURL = URL(fileURLWithPath: "/Users/example/Movies/Dune.Part.Two.mkv")
  let t0 = Date(timeIntervalSinceReferenceDate: 30_000)
  let started = LocalMediaParser.trackForAudioPlayer(
    player: .potPlayer, audioActive: true, windowTitle: "Dune.Part.Two.mkv - PotPlayerX",
    documentURL: fileURL, duration: 7200, hint: nil, now: t0)
  #expect(started?.title == "Dune.Part.Two")
  #expect(started?.playing == true)
  #expect(started?.position == 0)
  #expect(started?.duration == 7200)

  let t1 = t0.addingTimeInterval(12)
  let paused = LocalMediaParser.trackForAudioPlayer(
    player: .potPlayer, audioActive: false, windowTitle: "Dune.Part.Two.mkv - PotPlayerX",
    documentURL: fileURL, duration: 7200, hint: started, now: t1)
  #expect(paused?.playing == false)
  #expect(paused?.position == 12)
  #expect(paused?.elapsed(at: t1.addingTimeInterval(8)) == 12)

  let t2 = t1.addingTimeInterval(10)
  let resumed = LocalMediaParser.trackForAudioPlayer(
    player: .potPlayer, audioActive: true, windowTitle: "Dune.Part.Two.mkv - PotPlayerX",
    documentURL: fileURL, duration: 7200, hint: paused, now: t2)
  #expect(resumed?.playing == true)
  #expect(resumed?.position == 12)
  #expect(resumed?.elapsed(at: t2.addingTimeInterval(5)) == 17)
}

@Test @MainActor
func preferredTrackPrioritizesActivelyPlayingLocalMovieOverPausedPlayer() async throws {
  let suite = "arclet-local-priority-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let now = Date()
  let pausedMusic = Track(
    title: "Song", artist: "Artist", album: "", player: .music, playing: false,
    position: 30, duration: 180, artworkReference: "", sampledAt: now)
  let playingQT = Track(
    title: "Local Film", artist: "Movies", album: "", player: .quickTime, playing: true,
    position: 10, duration: 600, artworkReference: "", sampledAt: now)
  #expect(
    MediaController.preferredTrack(
      in: [pausedMusic, playingQT], chosen: nil, retaining: pausedMusic) == playingQT)

  let controller = MediaController(defaults: defaults, runningSources: { [] })
  #expect(controller.shouldPoll)
  controller.autoDetectBrowsers = false
  #expect(controller.shouldPoll)
  controller.autoDetectLocalPlayers = false
  #expect(!controller.shouldPoll)
}

@Test
func localMediaArtworkExtractsPosterFrameAndDurationFromMovieFile() async throws {
  let movieURL = FileManager.default.temporaryDirectory.appendingPathComponent(
    "arclet-local-artwork-\(UUID()).mov")
  defer { try? FileManager.default.removeItem(at: movieURL) }

  let writer = try AVAssetWriter(outputURL: movieURL, fileType: .mov)
  let settings: [String: Any] = [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: 64,
    AVVideoHeightKey: 64,
  ]
  let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
  let adaptor = AVAssetWriterInputPixelBufferAdaptor(
    assetWriterInput: input, sourcePixelBufferAttributes: nil)
  writer.add(input)
  writer.startWriting()
  writer.startSession(atSourceTime: .zero)
  var pixelBuffer: CVPixelBuffer?
  CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32ARGB, nil, &pixelBuffer)
  if let pixelBuffer {
    adaptor.append(pixelBuffer, withPresentationTime: .zero)
    adaptor.append(pixelBuffer, withPresentationTime: CMTime(seconds: 1.5, preferredTimescale: 600))
  }
  input.markAsFinished()
  await writer.finishWriting()

  let loaded = await LocalMediaArtwork.load(for: movieURL)
  #expect(loaded.duration >= 1.0)
  #expect(loaded.artwork != nil)
}

@Test
func chromeTabSwitchDoesNotReplacePlayingTabWithSilentActiveTab() throws {
  let youtubeURL = try #require(URL(string: "https://www.youtube.com/watch?v=dQw4w9WgXcQ"))
  let githubURL = try #require(URL(string: "https://github.com/trending"))
  let customPlayerURL = try #require(URL(string: "http://localhost:8080/watch"))

  let backgroundYouTube = BrowserTabCandidate(
    windowIndex: 1, tabIndex: 1, active: false, url: youtubeURL, title: "Song - YouTube")
  let activeGitHub = BrowserTabCandidate(
    windowIndex: 1, tabIndex: 2, active: true, url: githubURL, title: "Trending · GitHub")

  let orderedWithoutHint = BrowserTabSelection.prioritize(
    tabs: [backgroundYouTube, activeGitHub], audioActive: true, retaining: nil)
  #expect(orderedWithoutHint.ordered.first == backgroundYouTube)

  let playingCustomTrack = Track(
    title: "Local Stream", artist: "localhost", album: "", player: .chrome, playing: true,
    position: 45, duration: 1800, artworkReference: "", sampledAt: Date(),
    sourceURL: customPlayerURL, tabWindowIndex: 1, tabIndex: 1)
  let backgroundCustom = BrowserTabCandidate(
    windowIndex: 1, tabIndex: 1, active: false, url: customPlayerURL, title: "Local Stream")
  let orderedWithHint = BrowserTabSelection.prioritize(
    tabs: [backgroundCustom, activeGitHub], audioActive: true, retaining: playingCustomTrack)
  #expect(orderedWithHint.retained == backgroundCustom)
  #expect(orderedWithHint.ordered.first == backgroundCustom)
}
