@preconcurrency import AVFoundation
import AppKit
import Observation
@preconcurrency import Speech
import SwiftUI

private final class CameraDriver: @unchecked Sendable {
  let session = AVCaptureSession()
  private let queue = DispatchQueue(label: "app.arclet.camera", qos: .userInitiated)
  private var input: AVCaptureDeviceInput?

  func start() async -> String? {
    await withCheckedContinuation { continuation in
      queue.async {
        if self.input == nil {
          guard let device = AVCaptureDevice.default(for: .video) else {
            continuation.resume(returning: "No camera is available.")
            return
          }
          do {
            let input = try AVCaptureDeviceInput(device: device)
            guard self.session.canAddInput(input) else {
              continuation.resume(returning: "The camera could not be configured.")
              return
            }
            self.session.beginConfiguration()
            self.session.sessionPreset = .medium
            self.session.addInput(input)
            self.session.commitConfiguration()
            self.input = input
          } catch {
            continuation.resume(returning: "The camera is unavailable or in use.")
            return
          }
        }
        if !self.session.isRunning { self.session.startRunning() }
        continuation.resume(returning: self.session.isRunning ? nil : "The camera could not start.")
      }
    }
  }

  func stop() {
    queue.async {
      if self.session.isRunning { self.session.stopRunning() }
    }
  }
}

@MainActor
@Observable
final class CameraController {
  private let driver = CameraDriver()
  private var token = UUID()
  var running = false
  var loading = false
  var message: String?
  var session: AVCaptureSession { driver.session }

  func start() {
    guard !running, !loading else { return }
    let token = UUID()
    self.token = token
    loading = true
    message = nil
    Task {
      let access = AVCaptureDevice.authorizationStatus(for: .video)
      let granted =
        access == .notDetermined
        ? await AVCaptureDevice.requestAccess(for: .video) : access == .authorized
      guard token == self.token else { return }
      guard granted else {
        message = "Allow camera access in System Settings → Privacy & Security."
        loading = false
        return
      }
      let failure = await driver.start()
      guard token == self.token else { return }
      loading = false
      message = failure
      running = failure == nil
    }
  }

  func stop() {
    token = UUID()
    running = false
    loading = false
    driver.stop()
  }
}

struct CameraPreview: NSViewRepresentable {
  let session: AVCaptureSession

  func makeNSView(context: Context) -> PreviewView { PreviewView(session: session) }
  func updateNSView(_ view: PreviewView, context: Context) { view.updateMirroring() }

  final class PreviewView: NSView {
    private let video: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
      video = AVCaptureVideoPreviewLayer(session: session)
      super.init(frame: .zero)
      wantsLayer = true
      layer = video
      video.videoGravity = .resizeAspectFill
      updateMirroring()
    }

    required init?(coder: NSCoder) { nil }

    func updateMirroring() {
      guard let connection = video.connection, connection.isVideoMirroringSupported else { return }
      connection.automaticallyAdjustsVideoMirroring = false
      connection.isVideoMirrored = true
    }
  }
}

@MainActor
@Observable
final class SpeechController {
  private let engine = AVAudioEngine()
  private var recognitionTask: SFSpeechRecognitionTask?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var recognizer: SFSpeechRecognizer?
  private var tapInstalled = false
  private var token = UUID()
  var listening = false
  var loading = false
  var message: String?
  var transcript = ""
  var audioLevel = 0.0

  func start(context: [String]) {
    guard !listening, !loading else { return }
    let token = UUID()
    self.token = token
    loading = true
    message = nil
    transcript = ""
    Task {
      defer { if token == self.token { loading = false } }
      guard let recognizer = SFSpeechRecognizer(), recognizer.supportsOnDeviceRecognition,
        recognizer.isAvailable
      else {
        message = "On-device speech recognition is unavailable for this Mac or language."
        return
      }
      let speechAllowed = await withCheckedContinuation { continuation in
        SFSpeechRecognizer.requestAuthorization { status in
          continuation.resume(returning: status == .authorized)
        }
      }
      guard token == self.token else { return }
      let micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
      let micAllowed =
        micStatus == .notDetermined
        ? await AVCaptureDevice.requestAccess(for: .audio) : micStatus == .authorized
      guard token == self.token else { return }
      guard speechAllowed && micAllowed else {
        message = "Allow Speech Recognition and Microphone access in System Settings."
        return
      }
      do {
        try begin(recognizer: recognizer, token: token, context: context)
        listening = true
      } catch {
        stop()
        message = "The microphone could not start."
      }
    }
  }

  func stop() {
    token = UUID()
    listening = false
    loading = false
    audioLevel = 0
    if engine.isRunning { engine.stop() }
    if tapInstalled {
      engine.inputNode.removeTap(onBus: 0)
      tapInstalled = false
    }
    request?.endAudio()
    recognitionTask?.cancel()
    recognitionTask = nil
    request = nil
    recognizer = nil
  }

  private func begin(recognizer: SFSpeechRecognizer, token: UUID, context: [String]) throws {
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      throw CocoaError(.featureUnsupported)
    }
    self.recognizer = recognizer
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = true
    request.contextualStrings = Array(context.prefix(25))
    self.request = request
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      request.append(buffer)
      let level = Self.measureLevel(buffer)
      Task { @MainActor [weak self] in
        guard let self, self.token == token else { return }
        self.audioLevel = self.audioLevel * 0.45 + level * 0.55
      }
    }
    tapInstalled = true
    engine.prepare()
    try engine.start()
    recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
      let text = result?.bestTranscription.formattedString
      let ended = result?.isFinal == true
      let failed = error != nil
      Task { @MainActor in
        guard let self, self.token == token else { return }
        if let text { self.transcript = text }
        if ended || failed {
          self.stop()
          if failed { self.message = "Voice tracking stopped. Press Voice to resume." }
        }
      }
    }
  }

  private nonisolated static func measureLevel(_ buffer: AVAudioPCMBuffer) -> Double {
    guard let channel = buffer.floatChannelData?[0] else { return 0 }
    let count = Int(buffer.frameLength)
    guard count > 0 else { return 0 }
    var sum: Float = 0
    for i in stride(from: 0, to: count, by: max(1, count / 64)) {
      let sample = channel[i]
      if sample.isFinite { sum += sample * sample }
    }
    let samples = max(1, (count + max(1, count / 64) - 1) / max(1, count / 64))
    let rms = sqrt(Double(sum) / Double(samples))
    return min(1, rms * 6.5)
  }
}
