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
  var inputSamples: [Float] = [0.8, 0.2, -0.8, -0.2]
  var outputSamples = [Float](repeating: 1, count: inputSamples.count)
  func process() {
    inputSamples.withUnsafeMutableBufferPointer { input in
      outputSamples.withUnsafeMutableBufferPointer { output in
        let size = UInt32(input.count * MemoryLayout<Float>.stride)
        var inputList = AudioBufferList(
          mNumberBuffers: 1,
          mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: size, mData: input.baseAddress))
        var outputList = AudioBufferList(
          mNumberBuffers: 1,
          mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: size, mData: output.baseAddress))
        render.render(input: &inputList, output: &outputList)
      }
    }
  }
  process()
  #expect(outputSamples == [0, 0, 0, 0])
  render.enable()
  process()
  #expect(outputSamples[0] < 0.8 && outputSamples[0] > 0.4)
  #expect(outputSamples[1] < 0.2 && outputSamples[1] > 0.1)
  for _ in 0..<120 { process() }
  #expect(abs(outputSamples[0] - 0.4) < 0.0001)
  #expect(abs(outputSamples[3] + 0.1) < 0.0001)
}

@Test @MainActor
func mixerRowsRenderWithAnAppLevelAndPermissionState() throws {
  let app = AppAudioIdentity(
    id: "example.player", name: "Music Player", pid: 1, bundlePath: "/Applications/Fixture.app")
  let controls = VStack(spacing: 5) {
    MixerAppRow(
      row: AppAudioRow(app: app, status: .mixed),
      level: AppAudioLevel(percent: 69), accent: .cyan,
      setVolume: { _ in }, toggleMute: {}, reset: {}, retry: {})
    MixerAppRow(
      row: AppAudioRow(app: app, status: .issue(.capture)),
      level: AppAudioLevel(percent: 32), accent: .cyan,
      setVolume: { _ in }, toggleMute: {}, reset: {}, retry: {})
  }
  .padding(10)
  .frame(width: 304)
  .foregroundStyle(Ink.text)
  .background(Ink.popover)
  .environment(\.notchWindowGlassEnabled, false)
  let image = try #require(ImageRenderer(content: controls).cgImage)
  #expect(image.width == 304 && image.height > 65)
  if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
    let png = try #require(
      NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-mixer.png"))
  }
}
