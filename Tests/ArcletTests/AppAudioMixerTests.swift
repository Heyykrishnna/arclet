import AppKit
import CoreAudio
import SwiftUI
import Testing

@testable import Arclet

@Test
func appLevelsChangeIndependentlyAndMuteKeepsTheSelectedLevel() {
  var spotify = AppAudioLevel()
  var browser = AppAudioLevel()
  spotify.adjust(0.69)
  browser.adjust(0.42)
  spotify.muted = true
  #expect(spotify.gain == 0)
  #expect(spotify.percent == 69)
  #expect(browser.percent == 42 && browser.gain == 0.42)
  spotify.muted = false
  #expect(spotify.gain == 0.69)
  spotify.adjust(.nan)
  #expect(spotify.percent == 69)
  spotify.adjust(2)
  #expect(spotify.isDefault)
}

@Test
func mixerAcceptsAnIdentifiedTapAndRefusesAmbiguousPhysicalInputs() throws {
  let headphones = try #require(
    AppAudioLayout(deviceInputs: [1], aggregateInputs: [1, 2], tapChannels: 2, outputs: [2]))
  #expect(headphones.inputIndex == 1)
  let planar = try #require(
    AppAudioLayout(
      deviceInputs: [], aggregateInputs: [1, 1], tapChannels: 2, outputs: [1, 1], planar: true))
  #expect(planar.tapBuffers == [1, 1])
  #expect(
    AppAudioLayout(
      deviceInputs: [1], aggregateInputs: [1, 1, 1], tapChannels: 2, outputs: [1, 1], planar: true)
      == nil)
  #expect(
    AppAudioLayout(deviceInputs: [2], aggregateInputs: [2, 2], tapChannels: 2, outputs: [2]) == nil)
  #expect(
    AppAudioLayout(deviceInputs: [1], aggregateInputs: [2, 1], tapChannels: 2, outputs: [2]) == nil)
  #expect(
    AppAudioLayout(deviceInputs: [], aggregateInputs: [2], tapChannels: 2, outputs: [6]) == nil)
}

@Test
@available(macOS 15, *)
func mixerProbesSilentlyThenRampsStereoToTheRequestedLevel() throws {
  let layout = try #require(
    AppAudioLayout(deviceInputs: [], aggregateInputs: [2], tapChannels: 2, outputs: [2]))
  let render = AppAudioRender(layout: layout, sampleRate: 1_000)
  render.setGain(0.5)
