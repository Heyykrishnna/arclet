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
func openPanelWaitsForTheExitGracePeriodAfterPinOrInteractionEnds() {
  var hover = NotchHover()
  _ = hover.shouldClose(insidePanel: false, heldOpen: false, at: 20)
  let held = hover.shouldClose(insidePanel: false, heldOpen: true, at: 21)
  let released = hover.shouldClose(insidePanel: false, heldOpen: false, at: 22)
  let elapsed = hover.shouldClose(insidePanel: false, heldOpen: false, at: 22.20)
  #expect(!held && !released)
  #expect(elapsed)
}

@Test
func commandOpenAllowsPointerEntryBeforeArmingAutoClose() {
  var hover = NotchHover()
  hover.opened(waitingForPointer: true)
  let beforeEntry = [
    hover.shouldClose(insidePanel: false, heldOpen: false, at: 30),
    hover.shouldClose(insidePanel: false, heldOpen: false, at: 32),
  ]
  let entry = hover.shouldClose(insidePanel: true, heldOpen: false, at: 32.1)
  let afterEntry = [
    hover.shouldClose(insidePanel: false, heldOpen: false, at: 32.2),
    hover.shouldClose(insidePanel: false, heldOpen: false, at: 32.3),
    hover.shouldClose(insidePanel: false, heldOpen: false, at: 32.4),
  ]
  #expect(beforeEntry == [false, false])
  #expect(!entry)
  #expect(afterEntry == [false, false, true])
}

@Test
func pointerOpenCanCloseEvenIfTheFirstSampleIsAlreadyOutside() {
  var hover = NotchHover()
  hover.opened(waitingForPointer: true)
  hover.closed(manually: true)
  hover.opened(waitingForPointer: false)
  let firstExit = hover.shouldClose(insidePanel: false, heldOpen: false, at: 40)
  let sustainedExit = hover.shouldClose(insidePanel: false, heldOpen: false, at: 40.20)
  #expect(!firstExit)
  #expect(sustainedExit)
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
  #expect(MotionProfile.fluid.fadeDuration > balanced.fadeDuration)
}

@Test
func motionFrictionShapesOpenCloseSpringsAndDragResistance() {
  let profile = MotionProfile.fluid
  let crispOpen = profile.openSpring(friction: .crisp).value(
    target: 1.0, initialVelocity: 0.0, time: 0.08)
  let balancedOpen = profile.openSpring(friction: .balanced).value(
    target: 1.0, initialVelocity: 0.0, time: 0.08)
  let viscousOpen = profile.openSpring(friction: .viscous).value(
    target: 1.0, initialVelocity: 0.0, time: 0.08)
  let viscousClose = profile.closeSpring(friction: .viscous).value(
    target: 1.0, initialVelocity: 0.0, time: 0.08)

  #expect(crispOpen > balancedOpen)
  #expect(balancedOpen > viscousOpen)
  #expect(viscousOpen > viscousClose)
  #expect(MotionFriction.crisp.dragResistance < MotionFriction.balanced.dragResistance)
  #expect(MotionFriction.balanced.dragResistance < MotionFriction.viscous.dragResistance)
}

@Test
func notchDragPhysicsAppliesRubberBandFrictionAndCommitThresholds() {
  let crispPull = NotchDragPhysics.pullProgress(
    translationY: 90, maxTravel: 280, resistance: MotionFriction.crisp.dragResistance)
  let viscousPull = NotchDragPhysics.pullProgress(
    translationY: 90, maxTravel: 280, resistance: MotionFriction.viscous.dragResistance)
  let overPull = NotchDragPhysics.pullProgress(translationY: 2_000, maxTravel: 280, resistance: 1)

  #expect(crispPull > viscousPull)
  #expect(viscousPull > 0)
  #expect(overPull <= 1.0)
  #expect(NotchDragPhysics.pullProgress(translationY: -20, maxTravel: 280) == 0)

  let collapse = NotchDragPhysics.collapseProgress(translationY: -120, maxTravel: 280)
  #expect(collapse < 1 && collapse >= 0.06)
  #expect(NotchDragPhysics.collapseProgress(translationY: 15, maxTravel: 280) == 1)

  #expect(NotchDragPhysics.shouldCommitOpen(progress: 0.30, velocityY: 0))
  #expect(NotchDragPhysics.shouldCommitOpen(progress: 0.10, velocityY: 260))
  #expect(!NotchDragPhysics.shouldCommitOpen(progress: 0.12, velocityY: 40))

  #expect(NotchDragPhysics.shouldCommitClose(progress: 0.70, velocityY: 0))
  #expect(NotchDragPhysics.shouldCommitClose(progress: 0.92, velocityY: -280))
  #expect(!NotchDragPhysics.shouldCommitClose(progress: 0.90, velocityY: -30))
}

@Test
func notchPhaseChoreographsScaleOffsetAndChipTuck() {
  let start = NotchPhase(progress: 0)
  let mid = NotchPhase(progress: 0.5)
  let end = NotchPhase(progress: 1)

  #expect(start.chipScale == 1)
  #expect(end.chipScale < start.chipScale)
  #expect(start.contentScale < mid.contentScale)
  #expect(mid.contentScale < end.contentScale)
  #expect(end.contentScale == 1)
  #expect(start.contentOffset < end.contentOffset)
  #expect(end.contentOffset == 0)
  #expect(mid.rimPulse > start.rimPulse)
  #expect(mid.rimPulse > end.rimPulse)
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
  #expect(NotchFeedback.sliderStep.pattern == .levelChange)
  #expect(NotchFeedback.boundary.pattern == .alignment)
  #expect(NotchFeedback.snap.pattern == .alignment)
  #expect(NotchFeedback.success.pattern == .alignment)
  haptics.send(.sliderStep, enabled: true, at: 20.12)
  haptics.send(.sliderStep, enabled: true, at: 20.14)
  haptics.send(.sliderStep, enabled: true, at: 20.16)
  haptics.send(.boundary, enabled: true, at: 20.22)
  haptics.send(.success, enabled: true, at: 20.30)
  #expect(delivered == [.timerStep, .timerStep, .sliderStep, .sliderStep, .boundary, .success])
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

@Test
func balancedCollapseAndDockSettlePromptlyWithoutVisibleOvershoot() {
  let close = MotionProfile.balanced.closeSpring()
  let dock = NotchMotion.pill
  let closeProgress = close.value(target: 1.0, initialVelocity: 0, time: 0.27)
  let dockProgress = dock.value(target: 1.0, initialVelocity: 0, time: 0.18)
  #expect(closeProgress >= 0.975)
  #expect(dockProgress >= 0.97)
  for frame in 1...24 {
    let seconds = Double(frame) / 60
    #expect(close.value(target: 1.0, initialVelocity: 0, time: seconds) <= 1.01)
    #expect(dock.value(target: 1.0, initialVelocity: 0, time: seconds) <= 1.01)
  }
}

@Test
func surfaceButtonHoverScaleBoundsWideButtonExpansionToPreventScrollClipping() {
  #expect(SurfaceButton.hoverScale(for: 0) == 1.03)
  #expect(SurfaceButton.hoverScale(for: 24) == 1.03)
  #expect(SurfaceButton.hoverScale(for: 102) <= 1.03)
  let sidebarWidth: CGFloat = 102
  let sidebarOverhang = sidebarWidth * (SurfaceButton.hoverScale(for: sidebarWidth) - 1) / 2
  #expect(sidebarOverhang <= 1.51)
  let wideRowWidth: CGFloat = 500
  let wideOverhang = wideRowWidth * (SurfaceButton.hoverScale(for: wideRowWidth) - 1) / 2
  #expect(wideOverhang <= 1.51)
}
