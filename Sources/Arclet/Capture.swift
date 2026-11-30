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

