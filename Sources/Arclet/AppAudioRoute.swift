import CoreAudio
import Foundation
import Synchronization

enum AppAudioIssue: LocalizedError, Equatable, Sendable {
  case output, format, capture, silent, interrupted

  var errorDescription: String? {
    switch self {
    case .output: "This app uses a different audio output."
    case .format: "App volume is unavailable on this output."
    case .capture: "Allow Arclet under Screen & System Audio Recording, then retry."
    case .silent: "Play audio and check Arclet’s system audio permission, then retry."
    case .interrupted: "The audio route was interrupted. Retry to reconnect."
    }
  }
}

struct AppAudioLayout: Equatable, Sendable {
  let inputIndex: Int
  let tapBuffers: [UInt32]
  let outputChannels: [UInt32]

  init?(
    deviceInputs: [UInt32], aggregateInputs: [UInt32], tapChannels: UInt32, outputs: [UInt32],
    planar: Bool = false
  ) {
    guard (1...2).contains(tapChannels) else { return nil }
    let buffers = planar ? [UInt32](repeating: 1, count: Int(tapChannels)) : [tapChannels]
    guard aggregateInputs == deviceInputs + buffers,
      buffers.allSatisfy({ !deviceInputs.contains($0) }), [[1], [2], [1, 1]].contains(outputs)
    else { return nil }
    inputIndex = deviceInputs.count
    tapBuffers = buffers
    outputChannels = outputs
  }
}

struct AppAudioGainRamp {
  let start: Float
  let target: Float
  let rampFrames: Int

  func gain(frame: Int) -> Float {
    let progress = Float(min(rampFrames, frame)) / Float(rampFrames)
    return start + (target - start) * progress
  }
}

@available(macOS 15, *)
final class AppAudioRender: Sendable {
  private let target = Atomic<Float>(1)
  private let applied = Atomic<Float>(1)
  private let rendering = Atomic<Bool>(false)
  let signal = Atomic<UInt64>(0)
  let lastCallback = Atomic<UInt64>(0)
  let invalidOutput = Atomic<Bool>(false)
  private let layout: AppAudioLayout
  private let rampFrames: Int

  init(layout: AppAudioLayout, sampleRate: Double) {
    self.layout = layout
    rampFrames = max(1, Int(sampleRate * 0.014))
  }

  func setGain(_ gain: Float) {
    target.store(gain, ordering: .relaxed)
  }

  func enable() { rendering.store(true, ordering: .releasing) }

  func render(input: UnsafePointer<AudioBufferList>, output: UnsafeMutablePointer<AudioBufferList>)
  {
    let inputBuffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
    let outputBuffers = UnsafeMutableAudioBufferListPointer(output)
    for buffer in outputBuffers {
      if let bytes = buffer.mData { memset(bytes, 0, Int(buffer.mDataByteSize)) }
    }
    let started = rendering.load(ordering: .acquiring)
    guard inputBuffers.count == layout.inputIndex + layout.tapBuffers.count,
      outputBuffers.count == layout.outputChannels.count
    else {
      if started { invalidOutput.store(true, ordering: .relaxed) }
      return
    }
    let left = inputBuffers[layout.inputIndex]
    let right = inputBuffers[layout.inputIndex + layout.tapBuffers.count - 1]
    let sampleStride = Int(layout.tapBuffers[0])
    guard left.mNumberChannels == layout.tapBuffers[0],
      right.mNumberChannels == layout.tapBuffers.last,
      left.mDataByteSize == right.mDataByteSize
    else {
      if started { invalidOutput.store(true, ordering: .relaxed) }
      return
    }
    guard let leftBytes = left.mData, let rightBytes = right.mData else { return }
    let frameCount = Int(left.mDataByteSize) / (MemoryLayout<Float>.stride * sampleStride)
    guard frameCount > 0 else { return }
    for (index, buffer) in outputBuffers.enumerated() {
      guard buffer.mData != nil, buffer.mNumberChannels == layout.outputChannels[index],
        Int(buffer.mDataByteSize) / (MemoryLayout<Float>.stride * Int(buffer.mNumberChannels))
          >= frameCount
      else {
