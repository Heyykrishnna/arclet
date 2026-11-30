import SwiftUI

struct FocusPage: View {
  let workspace: Workspace
  let accent: Color
  @ViewState private var task = ""
  @ViewState private var scrub: TimerScrub?
  @GestureState private var isDragging = false
  @FocusState private var rulerFocused: Bool
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchRequestKeyboard) private var requestKeyboard
  @Environment(\.colorScheme) private var scheme
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var timerInk: Color {
    scheme == .light
      ? Color(red: 0.31, green: 0.17, blue: 0.095)
      : Color(red: 1, green: 0.89, blue: 0.71)
  }

  var body: some View {
    HStack(spacing: 9) {
      timerPanel.padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { TimerGlass() }
      Card { taskPanel }
    }
  }

  private var timerPanel: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Spacer()
        GlassMenu(
          title: "Timer mode", value: workspace.timer.mode.rawValue,
          choices: TimerMode.allCases.map { mode in
            GlassChoice(title: mode.rawValue, selected: mode == workspace.timer.mode) {
              workspace.setTimerMode(mode)
            }
          }
        )
      }
      Spacer(minLength: 0)
      let seconds = scrub?.seconds ?? workspace.timer.seconds(at: workspace.date)
      VStack(spacing: 7) {
        DotClock(time: Workspace.clockText(seconds), color: timerInk)
          .frame(width: 192, height: 43)
        HStack(spacing: 7) {
          GlyphButton(
            icon: "minus", title: "Subtract 1 minute", color: timerInk, size: 26
          ) { stepTimer(by: -60) }
          .disabled(seconds <= TimerState.adjustmentRange.lowerBound || scrub != nil)
          timerRuler(seconds: seconds)
          GlyphButton(
            icon: "plus", title: "Add 1 minute", color: timerInk, size: 26
          ) { stepTimer(by: 60) }
          .disabled(seconds >= TimerState.adjustmentRange.upperBound || scrub != nil)
        }
        .frame(maxWidth: 278)
      }
      .frame(maxWidth: .infinity)
      Spacer(minLength: 0)
      HStack(spacing: 7) {
        let running = workspace.timer.deadline != nil
        ActionButton(
          title: running ? "Pause" : "Start", icon: running ? "pause.fill" : "play.fill",
          tint: accent
        ) {
          workspace.toggleTimer()
        }
        ActionButton(title: "Reset", icon: "arrow.counterclockwise") { workspace.resetTimer() }
      }
      .frame(maxWidth: .infinity)
      .liquidGroup()
    }
  }

