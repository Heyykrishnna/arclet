import Foundation
import Testing

@testable import Arclet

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
