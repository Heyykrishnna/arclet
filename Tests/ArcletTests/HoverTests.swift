import Foundation
import SwiftUI
import Testing

@testable import Arclet

@Test
func firstHoverSampleStartsOpeningWithoutDwell() {
  var hover = NotchHover()
  let opens = hover.shouldOpen(
    insideChip: true, insideRearmArea: true, hoverEnabled: true)
  #expect(opens)
}

@Test
func hoverExitAllowsAQuickReturnAndThenCloses() {
  var hover = NotchHover()
  let firstExit = hover.shouldClose(insidePanel: false, heldOpen: false, at: 10)
  let briefExit = hover.shouldClose(insidePanel: false, heldOpen: false, at: 10.12)
  let returnToPanel = hover.shouldClose(insidePanel: true, heldOpen: false, at: 10.13)
  let secondExit = hover.shouldClose(insidePanel: false, heldOpen: false, at: 10.15)
  let sustainedExit = hover.shouldClose(insidePanel: false, heldOpen: false, at: 10.34)
  #expect(!firstExit && !briefExit && !returnToPanel && !secondExit)
  #expect(sustainedExit)
}

@Test
func shellExpandsBeforeItsContentsAndReachesFullOpacityBeforeSettling() {
  #expect(NotchPhase(progress: 0.18).width(from: 266, to: 650) > 340)
  #expect(NotchPhase(progress: 0.18).panelOpacity == 0)
  #expect(NotchPhase(progress: 0.35).panelOpacity > 0.18)
  #expect(NotchPhase(progress: 0.76).panelOpacity == 1)
}

@Test
func clickingCloseRequiresLeavingTheNotchBeforeHoverCanOpenAgain() {
  var hover = NotchHover()
  hover.closed(manually: true)
  let stillOnNotch = hover.shouldOpen(insideChip: true, insideRearmArea: true, hoverEnabled: true)
  let nearNotch = hover.shouldOpen(insideChip: false, insideRearmArea: true, hoverEnabled: true)
  let backOnNotch = hover.shouldOpen(insideChip: true, insideRearmArea: true, hoverEnabled: true)
  let away = hover.shouldOpen(insideChip: false, insideRearmArea: false, hoverEnabled: true)
  let returned = hover.shouldOpen(insideChip: true, insideRearmArea: true, hoverEnabled: true)
  let clickOnly = hover.shouldOpen(insideChip: true, insideRearmArea: true, hoverEnabled: false)
  #expect(!stillOnNotch && !nearNotch && !backOnNotch && !away)
  #expect(returned)
  #expect(!clickOnly)
}

@Test
func openPanelStaysOpenWhilePinnedOrAControlHasFocus() {
  var hover = NotchHover()
  _ = hover.shouldClose(insidePanel: false, heldOpen: false, at: 20)
  let held = hover.shouldClose(insidePanel: false, heldOpen: true, at: 21)
  let released = hover.shouldClose(insidePanel: false, heldOpen: false, at: 22)
  let elapsed = hover.shouldClose(insidePanel: false, heldOpen: false, at: 22.18)
  #expect(!held && !released)
  #expect(elapsed)
}

@Test
func hoverSpringsGetThePanelMovingEarlyAndSettleWithoutAVisibleBounce() {
  let firstFrame = MotionProfile.balanced.spring.value(
    target: 1.0, initialVelocity: 0.0, time: 1.0 / 60)
  let early = MotionProfile.balanced.spring.value(target: 1.0, initialVelocity: 0.0, time: 0.075)
  let settled = MotionProfile.balanced.spring.value(target: 1.0, initialVelocity: 0.0, time: 0.32)
  let reverse = MotionProfile.balanced.spring.value(target: -1.0, initialVelocity: 0.0, time: 0.075)
  #expect((0.035...0.055).contains(firstFrame))
  #expect(NotchPhase(progress: early).panelOpacity > 0.24)
  #expect((0.98...1.01).contains(settled))
  #expect(abs(early + reverse) < 0.0001)
}

@Test
func motionProfilesChangeTheResponseAndFadeTogether() {
  let sampleTime = 0.10
  let quick = MotionProfile.quick
  let balanced = MotionProfile.balanced
  let gentle = MotionProfile.gentle
  let quickProgress = quick.spring.value(target: 1.0, initialVelocity: 0.0, time: sampleTime)
  let balancedProgress = balanced.spring.value(target: 1.0, initialVelocity: 0.0, time: sampleTime)
  let gentleProgress = gentle.spring.value(target: 1.0, initialVelocity: 0.0, time: sampleTime)
  #expect(quickProgress > balancedProgress)
  #expect(balancedProgress > gentleProgress)
  #expect(quick.fadeDuration < balanced.fadeDuration)
  #expect(balanced.fadeDuration < gentle.fadeDuration)
}

@Test
func compactAndExpandedNotchesUseTheSameAnchorAtADisplayEdge() {
  let geometry = NotchGeometry(
    screen: CGRect(x: -840, y: 30, width: 840, height: 700),
    left: nil, right: nil, safeTop: 0
  )
  let frames = geometry.alignedFrames(
    compact: CGSize(width: 156, height: 30),
    expanded: CGSize(width: 740, height: 310),
    offset: 80
  )
  #expect(frames.expanded.maxX == geometry.screen.maxX)
  #expect(frames.expanded.midX == frames.compact.midX)
  #expect(frames.expanded.maxY == frames.compact.maxY)
  #expect(PanelDensity.standard.width > 700)
  #expect(PanelDensity.standard.height < 330)
}

@Test @MainActor
func hapticFeedbackRespectsItsSettingAndCoalescesRapidActions() {
  var delivered: [NotchFeedback] = []
  let haptics = NotchHaptics { delivered.append($0) }
  haptics.send(.open, enabled: false, at: 10)
  haptics.send(.open, enabled: true, at: 10)
  haptics.send(.selection, enabled: true, at: 10.03)
  haptics.send(.selection, enabled: true, at: 10.08)
  haptics.send(.control, enabled: true, at: 10.10)
  haptics.send(.control, enabled: true, at: 10.16)
  haptics.send(.dropTarget, enabled: true, at: 10.24)
  haptics.send(.close, enabled: true, at: 10.33)
  #expect(delivered == [.open, .selection, .control, .dropTarget, .close])
}

@Test @MainActor
func timerDetentsUseLevelFeedbackAndCoalesceRapidUpdates() {
  var delivered: [NotchFeedback] = []
  let haptics = NotchHaptics { delivered.append($0) }
  haptics.send(.timerStep, enabled: false, at: 20)
  haptics.send(.timerStep, enabled: true, at: 20.01)
  haptics.send(.timerStep, enabled: true, at: 20.031)
  haptics.send(.timerStep, enabled: true, at: 20.06)
  haptics.send(.control, enabled: true, at: 20.061)
  #expect(NotchFeedback.timerStep.pattern == .levelChange)
  #expect(delivered == [.timerStep, .timerStep])
}

@Test
func onlyOneInstanceCanOwnTheNotchAtATime() throws {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent("arclet-lock-\(UUID())")
  defer { try? FileManager.default.removeItem(at: url) }
  do {
    let owner = try #require(NotchInstanceLock(url: url))
    withExtendedLifetime(owner) {
      let duplicate = NotchInstanceLock(url: url)
      #expect(duplicate == nil)
    }
  }
  let replacement = NotchInstanceLock(url: url)
  #expect(replacement != nil)
}
