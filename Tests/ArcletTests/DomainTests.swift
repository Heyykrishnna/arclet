import AppKit
import PDFKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func hardwarePanelStaysAnchoredToOffCenterCutout() {
  let screen = CGRect(x: -1_500, y: -150, width: 1_500, height: 900)
  let left = CGRect(x: -1_500, y: 714, width: 630, height: 36)
  let right = CGRect(x: -661, y: 714, width: 661, height: 36)
  let geometry = NotchGeometry(screen: screen, left: left, right: right, safeTop: 36)
  #expect(geometry.cutoutWidth == 209)
  #expect(geometry.compactHeight == 36)
  let compact = geometry.frame(width: 291, height: 36)
  let expanded = geometry.frame(width: 650, height: 348)
  #expect(compact.midX == -765.5)
  #expect(expanded.midX == compact.midX)
  #expect(compact.maxY == 750)
  #expect(expanded.maxY == 750)
}

@Test
func virtualNotchUsesDisplayBoundsAndClampsLargeWindows() {
  let screen = CGRect(x: 1_500, y: 180, width: 420, height: 320)
  let geometry = NotchGeometry(screen: screen, left: nil, right: nil, safeTop: 0)
  #expect(geometry.cutoutWidth == nil)
  #expect(geometry.frame(width: 150, height: 30, offset: 25).midX == 1_735)
  #expect(
    geometry.frame(width: 650, height: 390, offset: 400)
      == CGRect(x: 1_500, y: 180, width: 420, height: 314))
}

@Test
func timerSurvivesPauseAndFinishesOnlyOnceAfterSleep() throws {
  let morning = Date(timeIntervalSince1970: 10_000)
  var state = TimerState()
  state.reset(mode: .shortBreak, minutes: 1)
  state.start(at: morning)
  state.pause(at: morning.addingTimeInterval(19.3))
  #expect(state.seconds(at: morning.addingTimeInterval(40)) == 41)
  state.start(at: morning.addingTimeInterval(40))
  let persisted = try JSONEncoder().encode(state)
  var restored = try JSONDecoder().decode(TimerState.self, from: persisted)
  #expect(restored.seconds(at: morning.addingTimeInterval(79)) == 2)
  let finished = restored.finishIfNeeded(at: morning.addingTimeInterval(600))
  let finishedAgain = restored.finishIfNeeded(at: morning.addingTimeInterval(601))
  #expect(finished)
  #expect(!finishedAgain)
  restored.start(at: morning.addingTimeInterval(700))
  #expect(restored.seconds(at: morning.addingTimeInterval(700)) == 60)
}

@Test
func timedLyricsHandleOffsetsMultipleTimestampsAndInvalidRows() {
  let lyrics = Lyrics.parse(
    """
    [ti:Arc]
    [offset:-250]
    [00:03.5][00:05.75]Second line
    [00:00.1]First line
    [00:61.1]Invalid time
    [00:32.1]
    """)
  #expect(lyrics.map(\.text) == ["First line", "Second line", "Second line"])
  #expect(lyrics.map(\.time) == [0, 3.25, 5.5])
}

