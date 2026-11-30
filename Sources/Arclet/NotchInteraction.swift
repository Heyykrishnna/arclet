import AppKit
import Darwin
import SwiftUI

enum NotchMotion {
  static let spring = Spring(mass: 1, stiffness: 425, damping: 41)
  static let control = Spring(mass: 0.72, stiffness: 370, damping: 30)
}

enum NotchFeedback: Equatable, Sendable {
  case open
  case close
  case selection
  case control
  case dropTarget
  case timerStep

  var pattern: NSHapticFeedbackManager.FeedbackPattern {
    switch self {
    case .open, .dropTarget: .alignment
    case .close, .control: .generic
    case .selection, .timerStep: .levelChange
    }
  }
}

@MainActor
final class NotchHaptics {
  private let perform: (NotchFeedback) -> Void
  private var lastFeedback: TimeInterval?

  init(
    perform: @escaping (NotchFeedback) -> Void = { feedback in
      NSHapticFeedbackManager.defaultPerformer.perform(
        feedback.pattern, performanceTime: feedback == .timerStep ? .now : .drawCompleted)
    }
  ) {
    self.perform = perform
  }

  func send(_ feedback: NotchFeedback, enabled: Bool, at time: TimeInterval) {
    let minimumInterval = feedback == .timerStep ? 0.045 : 0.07
    guard enabled, lastFeedback.map({ time >= $0 + minimumInterval }) ?? true else { return }
    lastFeedback = time
    perform(feedback)
  }
}

final class NotchInstanceLock {
  private let descriptor: Int32

  init?(url: URL) {
    let descriptor = open(url.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
    guard descriptor >= 0 else { return nil }
    guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
      close(descriptor)
      return nil
    }
    self.descriptor = descriptor
  }

  deinit { close(descriptor) }
}

private struct NotchFeedbackKey: EnvironmentKey {
  static let defaultValue: @MainActor @Sendable (NotchFeedback) -> Void = { _ in }
}

private struct NotchRequestKeyboardKey: EnvironmentKey {
  static let defaultValue: @MainActor @Sendable () -> Void = {}
}

private struct NotchReducedMotionKey: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  var notchRequestKeyboard: @MainActor @Sendable () -> Void {
    get { self[NotchRequestKeyboardKey.self] }
    set { self[NotchRequestKeyboardKey.self] = newValue }
  }

  var notchFeedback: @MainActor @Sendable (NotchFeedback) -> Void {
    get { self[NotchFeedbackKey.self] }
    set { self[NotchFeedbackKey.self] = newValue }
  }

  var notchReducedMotion: Bool {
    get { self[NotchReducedMotionKey.self] }
    set { self[NotchReducedMotionKey.self] = newValue }
  }
}
