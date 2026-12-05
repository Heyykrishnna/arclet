import AppKit
import Darwin
import SwiftUI

enum NotchMotion {
  static let control = Spring(mass: 0.56, stiffness: 500, damping: 29)
  static let micro = Spring(mass: 0.50, stiffness: 520, damping: 27)
  static let pill = Spring(mass: 0.62, stiffness: 530, damping: 33)
  static let media = Spring(mass: 0.62, stiffness: 425, damping: 25)
  static let page = Spring(mass: 0.68, stiffness: 420, damping: 28)
}

enum MotionFriction: String, CaseIterable, Identifiable {
  case crisp = "Crisp"
  case balanced = "Balanced"
  case viscous = "Viscous"

  var id: Self { self }

  var massScale: Double {
    switch self {
    case .crisp: 0.90
    case .balanced: 1.04
    case .viscous: 1.28
    }
  }

  var stiffnessScale: Double {
    switch self {
    case .crisp: 1.10
    case .balanced: 1.0
    case .viscous: 0.90
    }
  }

  var dampingScale: Double {
    switch self {
    case .crisp: 0.92
    case .balanced: 1.0
    case .viscous: 1.22
    }
  }

  var dragResistance: CGFloat {
    switch self {
    case .crisp: 0.78
    case .balanced: 1.0
    case .viscous: 1.34
    }
  }
}

enum MotionProfile: String, CaseIterable, Identifiable {
  case quick = "Quick"
  case balanced = "Balanced"
  case gentle = "Gentle"
  case fluid = "Fluid"

  var id: Self { self }

  var spring: Spring {
    switch self {
    case .quick: Spring(mass: 1, stiffness: 525, damping: 45)
    case .balanced: Spring(mass: 1, stiffness: 425, damping: 41)
    case .gentle: Spring(mass: 1, stiffness: 295, damping: 34)
    case .fluid: Spring(mass: 1.08, stiffness: 340, damping: 25)
    }
  }

  func openSpring(friction: MotionFriction = .balanced) -> Spring {
    let base = spring
    return Spring(
      mass: base.mass * friction.massScale * 0.88,
      stiffness: base.stiffness * friction.stiffnessScale * 1.14,
      damping: base.damping * friction.dampingScale * 0.88
    )
  }

  func closeSpring(friction: MotionFriction = .balanced) -> Spring {
    let base = spring
    return Spring(
      mass: base.mass * friction.massScale * 0.90,
      stiffness: base.stiffness * friction.stiffnessScale * 1.07,
      damping: base.damping * friction.dampingScale * 0.96
    )
  }

  var fadeDuration: Double {
    switch self {
    case .quick: 0.11
    case .balanced: 0.15
    case .gentle: 0.21
    case .fluid: 0.18
    }
  }
}

enum NotchFeedback: Equatable, Sendable {
  case open
  case close
  case selection
  case control
  case dropTarget
  case timerStep
  case sliderStep
  case boundary
  case snap
  case success

  var pattern: NSHapticFeedbackManager.FeedbackPattern {
    switch self {
    case .open, .dropTarget, .boundary, .snap, .success: .alignment
    case .close, .control: .generic
    case .selection, .timerStep, .sliderStep: .levelChange
    }
  }

  var performanceTime: NSHapticFeedbackManager.PerformanceTime {
    switch self {
    case .open, .close, .dropTarget: .drawCompleted
    case .selection, .control, .timerStep, .sliderStep, .boundary, .snap, .success: .now
    }
  }

  var minimumInterval: TimeInterval {
    switch self {
    case .sliderStep: 0.036
    case .timerStep, .boundary, .snap: 0.045
    case .open, .close, .selection, .control, .dropTarget, .success: 0.07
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
        feedback.pattern, performanceTime: feedback.performanceTime)
      if feedback == .success {
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(65))
          NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
      }
    }
  ) {
    self.perform = perform
  }

  func send(_ feedback: NotchFeedback, enabled: Bool, at time: TimeInterval) {
    guard enabled, lastFeedback.map({ time >= $0 + feedback.minimumInterval }) ?? true else {
      return
    }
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
