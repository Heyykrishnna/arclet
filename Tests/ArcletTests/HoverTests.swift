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

