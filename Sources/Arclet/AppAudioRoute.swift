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
        if started { invalidOutput.store(true, ordering: .relaxed) }
        return
      }
    }

    let now = DispatchTime.now().uptimeNanoseconds
    lastCallback.store(now, ordering: .relaxed)
    let leftSamples = leftBytes.assumingMemoryBound(to: Float.self)
    let rightSamples = rightBytes.assumingMemoryBound(to: Float.self)
    if stride(from: 0, to: frameCount, by: 4).contains(where: { frame in
      let sample = frame * sampleStride
      return abs(leftSamples[sample]) > 0.000_08
        || abs(rightSamples[sample + sampleStride - 1]) > 0.000_08
    }) {
      signal.store(now, ordering: .relaxed)
    }
    guard started else { return }

    let ramp = AppAudioGainRamp(
      start: applied.load(ordering: .relaxed), target: target.load(ordering: .relaxed),
      rampFrames: rampFrames)
    let totalOutputChannels = layout.outputChannels.reduce(0, +)
    var firstChannel = 0
    for buffer in outputBuffers {
      guard let destination = buffer.mData?.assumingMemoryBound(to: Float.self) else { return }
      let channels = Int(buffer.mNumberChannels)
      for frame in 0..<frameCount {
        let base = frame * sampleStride
        let left = leftSamples[base]
        let right = rightSamples[base + sampleStride - 1]
        let gain = ramp.gain(frame: frame + 1)
        for channel in 0..<channels {
          let sample =
            totalOutputChannels == 1
            ? (left + right) * 0.5 : (firstChannel + channel == 0 ? left : right)
          destination[frame * channels + channel] =
            sample.isFinite ? min(1, max(-1, sample * gain)) : 0
        }
      }
      firstChannel += channels
    }
    applied.store(ramp.gain(frame: frameCount), ordering: .relaxed)
  }
}

@available(macOS 15, *)
final class AppAudioRoute {
  let source: AppAudioSource
  let output: AudioDeviceID
  let startedAt = DispatchTime.now().uptimeNanoseconds
  private var tap = AudioObjectID(kAudioObjectUnknown)
  private var aggregate = AudioObjectID(kAudioObjectUnknown)
  private var procedure: AudioDeviceIOProcID?
  private var started = false
  private(set) var adjusted = false
  private var tapDescription: CATapDescription?
  private var render: AppAudioRender?

  init(source: AppAudioSource, output: AudioDeviceID) throws {
    self.source = source
    self.output = output
    var ready = false
    defer { if !ready { stop() } }

    var outputUID: CFString?
    guard output != kAudioObjectUnknown, source.onDefaultOutput,
      MixerHAL.read(output, kAudioDevicePropertyDeviceUID, into: &outputUID),
      let outputUID,
      let deviceInputs = MixerHAL.channels(output, scope: kAudioDevicePropertyScopeInput)
    else { throw AppAudioIssue.output }

    let uid = outputUID as String
    let description = CATapDescription(processes: source.processes, deviceUID: uid, stream: 0)
    description.name = "Arclet App Audio"
    description.isPrivate = true
    description.muteBehavior = .unmuted
    guard AudioHardwareCreateProcessTap(description, &tap) == noErr else {
      throw AppAudioIssue.capture
    }
    tapDescription = description
    var tapUID: CFString?
    guard MixerHAL.read(tap, kAudioTapPropertyUID, into: &tapUID), let tapUID else {
      throw AppAudioIssue.capture
    }

    let configuration: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Arclet App Audio",
      kAudioAggregateDeviceUIDKey: MixerHAL.privateMixerUIDPrefix + UUID().uuidString,
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceMainSubDeviceKey: uid,
      kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: uid]],
      kAudioAggregateDeviceTapListKey: [
        [kAudioSubTapUIDKey: tapUID as String, kAudioSubTapDriftCompensationKey: true]
      ],
    ]
    guard AudioHardwareCreateAggregateDevice(configuration as CFDictionary, &aggregate) == noErr
    else { throw AppAudioIssue.format }

    let format = try Self.validate(aggregate: aggregate, tap: tap, deviceInputs: deviceInputs)
    let render = AppAudioRender(layout: format.layout, sampleRate: format.sampleRate)
    self.render = render
    guard
      AudioDeviceCreateIOProcIDWithBlock(
        &procedure, aggregate, nil,
        { _, input, _, output, _ in
          render.render(input: input, output: output)
        }) == noErr,
      let procedure, AudioDeviceStart(aggregate, procedure) == noErr
    else { throw AppAudioIssue.capture }
    started = true
    ready = true
  }

  func update(gain: Float, now: UInt64) throws -> Bool {
    guard let render, let tapDescription else { throw AppAudioIssue.interrupted }
    render.setGain(gain)
    let signal = render.signal.load(ordering: .relaxed)
    if !adjusted {
      if signal > 0 {
        tapDescription.muteBehavior = .mutedWhenTapped
        var key = MixerHAL.address(kAudioTapPropertyDescription)
        var description: CATapDescription? = tapDescription
        let size = UInt32(MemoryLayout<CATapDescription?>.size)
        let status = withUnsafePointer(to: &description) { pointer in
          AudioObjectSetPropertyData(tap, &key, 0, nil, size, pointer)
        }
        guard status == noErr else { throw AppAudioIssue.capture }
        render.enable()
        adjusted = true
      } else if Self.elapsed(since: startedAt, now: now) > 5 {
        throw AppAudioIssue.silent
      }
    } else if render.invalidOutput.load(ordering: .relaxed)
      || Self.elapsed(since: render.lastCallback.load(ordering: .relaxed), now: now) > 2
      || Self.elapsed(since: signal, now: now) > 8
    {
      throw AppAudioIssue.interrupted
    }
    return adjusted
  }

  private static func elapsed(since timestamp: UInt64, now: UInt64) -> Double {
    now >= timestamp ? Double(now - timestamp) / 1_000_000_000 : 0
  }

  private static func validate(aggregate: AudioDeviceID, tap: AudioObjectID, deviceInputs: [UInt32])
    throws -> (layout: AppAudioLayout, sampleRate: Double)
  {
    var tapFormat = AudioStreamBasicDescription()
    guard MixerHAL.read(tap, kAudioTapPropertyFormat, into: &tapFormat),
      floatPCM(tapFormat), (1...2).contains(tapFormat.mChannelsPerFrame),
      tapFormat.mBytesPerFrame
        == (tapFormat.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
          ? 4 : 4 * tapFormat.mChannelsPerFrame),
      (8_000...384_000).contains(tapFormat.mSampleRate),
      let inputs = MixerHAL.channels(aggregate, scope: kAudioDevicePropertyScopeInput),
      let outputs = MixerHAL.channels(aggregate, scope: kAudioDevicePropertyScopeOutput),
      let layout = AppAudioLayout(
        deviceInputs: deviceInputs, aggregateInputs: inputs,
        tapChannels: tapFormat.mChannelsPerFrame, outputs: outputs,
        planar: tapFormat.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0),
      let streams = MixerHAL.identifiers(
        aggregate, kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeOutput),
      !streams.isEmpty
    else { throw AppAudioIssue.format }

    let validOutput = streams.allSatisfy { stream in
      var format = AudioStreamBasicDescription()
      return MixerHAL.read(stream, kAudioStreamPropertyVirtualFormat, into: &format)
        && floatPCM(format)
        && abs(format.mSampleRate - tapFormat.mSampleRate) < 1
        && (1...2).contains(format.mChannelsPerFrame)
        && format.mBytesPerFrame
          == (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
            ? 4 : 4 * format.mChannelsPerFrame)
    }
    guard validOutput else { throw AppAudioIssue.format }
    return (layout, tapFormat.mSampleRate)
  }

  private static func floatPCM(_ format: AudioStreamBasicDescription) -> Bool {
    format.mFormatID == kAudioFormatLinearPCM && format.mBitsPerChannel == 32
      && format.mFormatFlags & kAudioFormatFlagIsFloat != 0
      && format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0
      && format.mFormatFlags & kAudioFormatFlagIsPacked != 0
  }

  func stop() {
    if let procedure {
      if started { AudioDeviceStop(aggregate, procedure) }
      AudioDeviceDestroyIOProcID(aggregate, procedure)
      self.procedure = nil
    }
    started = false
    if aggregate != kAudioObjectUnknown {
      AudioHardwareDestroyAggregateDevice(aggregate)
      aggregate = kAudioObjectUnknown
    }
    if tap != kAudioObjectUnknown {
      AudioHardwareDestroyProcessTap(tap)
      tap = kAudioObjectUnknown
    }
  }

  deinit { stop() }
}
