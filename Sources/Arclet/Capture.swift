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

