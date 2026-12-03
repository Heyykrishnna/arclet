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
