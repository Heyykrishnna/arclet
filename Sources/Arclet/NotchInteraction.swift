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

