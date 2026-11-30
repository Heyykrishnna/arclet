import AppKit
import Testing

@testable import Arclet

@Test
func liquidSliderClampsScrubsAndKeepsTheExactEndpoints() {
  let timeline = SliderScale(range: 0...213)
  #expect(timeline.value(at: -1) == 0)
  #expect(timeline.value(at: 1.2) == 213)
  #expect(timeline.value(at: 0.5) == 106.5)
  #expect(timeline.normalized(106.5) == 0.5)
  let alignment = SliderScale(range: -80...80, step: 1)
  #expect(alignment.quantized(14.7) == 15)
  #expect(alignment.quantized(-100) == -80)
  #expect(alignment.normalized(80) == 1)
  #expect(SliderScale(range: 10...49, step: 7).value(at: 1) == 49)
}

@Test
func localPlaybackSeekIsImmediatelyReflectedAndDurationClamped() {
  let start = Date(timeIntervalSince1970: 50)
  let track = Track(
    title: "Test", artist: "Artist", album: "", player: .music, playing: true,
    position: 7, duration: 95, artworkReference: "", sampledAt: start)
  let seek = track.seeking(to: 72, at: start.advanced(by: 2))
  #expect(seek.signature == track.signature)
  #expect(seek.elapsed(at: start.advanced(by: 2)) == 72)
  #expect(seek.elapsed(at: start.advanced(by: 7)) == 77)
  #expect(track.seeking(to: 112, at: start).position == 95)
  #expect(track.seeking(to: -2, at: start).position == 0)
  #expect(track.seeking(to: .nan, at: start).position == 7)
}

@Test @MainActor
func backgroundDefaultsToBlackAndPersistsTheSelectedColor() throws {
  let suite = "arclet-background-color-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("Coastal", forKey: "glassFinish")
  let preferences = Workspace(defaults: defaults).background

  #expect(preferences.style == .black)
  #expect(preferences.appearance == .dark)
  preferences.style = .coast
  #expect(preferences.appearance == .light)
  preferences.color = BackdropRGB(red: 0.1, green: 0.13, blue: 0.16)
  preferences.style = .color

  let restored = BackdropPreferences(defaults: defaults)
  #expect(restored.style == .color)
  #expect(restored.color == preferences.color)
  #expect(restored.appearance == .dark)
  restored.color = BackdropRGB(red: 1, green: 0.9, blue: 0.8)
  #expect(restored.appearance == .light)
  restored.style = .black
  #expect(BackdropPreferences(defaults: defaults).style == .black)
}

