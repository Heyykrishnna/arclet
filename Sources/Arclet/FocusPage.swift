import SwiftUI

struct FocusPage: View {
  let workspace: Workspace
  let accent: Color
  @ViewState private var mode: FocusToolMode = .timer
  @ViewState private var task = ""
  @ViewState private var scrub: TimerScrub?
  @ViewState private var scrollSession = TimerScrollSession()
  @ViewState private var scrollScrubbing = false
  @ViewState private var showingStopFeedback = false
  @GestureState private var isDragging = false
  @FocusState private var rulerFocused: Bool
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchRequestKeyboard) private var requestKeyboard
  @Environment(\.colorScheme) private var scheme
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchSnapshot) private var snapshot

  private var timerInk: Color {
    scheme == .light
      ? Color(red: 0.31, green: 0.17, blue: 0.095)
      : Color(red: 1, green: 0.89, blue: 0.71)
  }

  private var motionAllowed: Bool { !reducedMotion && !systemReducedMotion }

  var body: some View {
    HStack(spacing: 9) {
      timerPanel.padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { TimerGlass() }
      Card { taskPanel }
    }
  }

  private var timerPanel: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        GlassSegments(
          title: "Focus tool", choices: FocusToolMode.allCases, selection: $mode
        ) { $0.rawValue }
        .frame(width: 142)
        Spacer(minLength: 4)
        if mode == .timer {
          GlassMenu(
            title: "Timer mode", value: workspace.timer.mode.rawValue,
            choices: TimerMode.allCases.map { timerMode in
              GlassChoice(title: timerMode.rawValue, selected: timerMode == workspace.timer.mode) {
                workspace.setTimerMode(timerMode)
              }
            }
          )
        }
      }
      .frame(height: 25)
      ZStack {
        if mode == .timer {
          countdownBody
            .transition(
              motionAllowed
                ? .move(edge: .leading).combined(with: .scale(scale: 0.965)).combined(
                  with: .opacity)
                : .opacity
            )
        } else {
          stopwatchBody
            .transition(
              motionAllowed
                ? .move(edge: .trailing).combined(with: .scale(scale: 0.965)).combined(
                  with: .opacity)
                : .opacity
            )
        }
      }
      .animation(motionAllowed ? .spring(NotchMotion.page) : nil, value: mode)
    }
  }

  private var countdownBody: some View {
    let seconds = scrub?.seconds ?? workspace.timer.seconds(at: workspace.date)
    let total = max(1, workspace.timer.total)
    let progress = min(1, max(0, Double(seconds) / Double(total)))
    return VStack(spacing: 8) {
      VStack(spacing: 7) {
        VStack(spacing: 5) {
          Text(Workspace.clockText(seconds))
            .font(.system(size: 36, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(timerInk)
            .contentTransition(.numericText(countsDown: true))
            .animation(
              scrub == nil && motionAllowed ? .spring(NotchMotion.micro) : nil, value: seconds
            )
            .frame(height: 38)
            .accessibilityHidden(true)
          Capsule()
            .fill(timerInk.opacity(0.14))
            .frame(width: 120, height: 3)
            .overlay(alignment: .leading) {
              Capsule()
                .fill(timerInk.opacity(workspace.timer.deadline != nil ? 0.85 : 0.45))
                .frame(width: max(4, 120 * CGFloat(progress)), height: 3)
            }
            .animation(
              scrub == nil && motionAllowed ? .spring(NotchMotion.control) : nil, value: progress)
        }
        HStack(spacing: 6) {
          GlyphButton(
            icon: "minus", title: "Subtract 1 minute", color: timerInk, size: 25
          ) { stepTimer(by: -60) }
          .disabled(seconds <= TimerState.adjustmentRange.lowerBound || scrub != nil)
          timerRuler(seconds: seconds)
          GlyphButton(
            icon: "plus", title: "Add 1 minute", color: timerInk, size: 25
          ) { stepTimer(by: 60) }
          .disabled(seconds >= TimerState.adjustmentRange.upperBound || scrub != nil)
        }
        .frame(maxWidth: 304)
        presetSlot(seconds: seconds)
          .frame(height: 24)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background {
        if !snapshot {
          ScrollWheelSurface { event in
            handleScrollWheel(event)
          }
        }
      }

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
      .frame(height: 30)
      .liquidGroup()
    }
  }

  @ViewBuilder
  private func presetSlot(seconds: Int) -> some View {
    if workspace.timer.mode == .focus, workspace.timer.deadline == nil {
      HStack(spacing: 5) {
        ForEach([15, 25, 45], id: \.self) { preset in
          let current = workspace.minutes(for: .focus) == preset && seconds == preset * 60
          Button {
            withAnimation(motionAllowed ? .spring(NotchMotion.micro) : nil) {
              workspace.setMinutes(preset, mode: .focus)
              workspace.setTimerMode(.focus)
            }
            feedback(.selection)
          } label: {
            Text("\(preset)m")
              .font(.system(size: 10, weight: current ? .semibold : .medium, design: .monospaced))
              .foregroundStyle(current ? timerInk : timerInk.opacity(0.68))
              .padding(.horizontal, 9).padding(.vertical, 3)
              .background(timerInk.opacity(current ? 0.18 : 0.07), in: Capsule())
          }
          .buttonStyle(SurfaceButton(restingGlass: false))
        }
      }
    } else if let deadline = workspace.timer.deadline {
      HStack(spacing: 4) {
        Image(systemName: "bell").font(.system(size: 9, weight: .semibold))
        Text("Ends at \(deadline.formatted(.dateTime.hour().minute()))")
          .font(.system(size: 10, weight: .medium, design: .monospaced))
      }
      .foregroundStyle(timerInk.opacity(0.76))
    } else {
      Text("\(workspace.timer.mode.rawValue) · Swipe ruler to adjust")
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(timerInk.opacity(0.58))
    }
  }

  private var stopwatchBody: some View {
    let elapsed = workspace.stopwatch.elapsed(at: workspace.date)
    return VStack(spacing: 8) {
      VStack(spacing: 8) {
        Text(Workspace.clockText(Int(elapsed)))
          .font(.system(size: 36, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(timerInk)
          .contentTransition(.numericText())
          .animation(motionAllowed ? .spring(NotchMotion.micro) : nil, value: Int(elapsed))
          .frame(height: 44)
        Group {
          if !workspace.stopwatch.laps.isEmpty {
            HStack(spacing: 6) {
              ForEach(Array(workspace.stopwatch.laps.prefix(3).enumerated()), id: \.offset) {
                index, lap in
                let number = workspace.stopwatch.laps.count - index
                Text("L\(number) \(Workspace.clockText(Int(lap)))")
                  .font(.system(size: 9, weight: .medium, design: .monospaced))
                  .foregroundStyle(timerInk.opacity(0.85))
                  .padding(.horizontal, 7).padding(.vertical, 3)
                  .background(timerInk.opacity(0.09), in: Capsule())
              }
            }
          } else {
            Text(workspace.stopwatch.running ? "Tracking elapsed time" : "Ready")
              .font(.system(size: 10, weight: .medium))
              .foregroundStyle(timerInk.opacity(0.58))
          }
        }
        .frame(height: 24)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      HStack(spacing: 7) {
        Group {
          if workspace.stopwatch.running || showingStopFeedback {
            SlideToConfirm(tint: accent, confirmed: showingStopFeedback) {
              guard workspace.stopwatch.running else { return }
              workspace.toggleStopwatch()
              showingStopFeedback = true
            }
          } else {
            ActionButton(
              title: elapsed > 0 ? "Resume" : "Start", icon: "play.fill", tint: accent
            ) { workspace.toggleStopwatch() }
          }
        }
        .frame(width: 126)
        .task(id: showingStopFeedback) {
          guard showingStopFeedback else { return }
          do {
            try await Task.sleep(for: .milliseconds(650))
            showingStopFeedback = false
          } catch {
            return
          }
        }
        ActionButton(title: "Lap", icon: "flag") { workspace.lapStopwatch() }
          .disabled(elapsed <= 0)
        ActionButton(title: "Reset", icon: "arrow.counterclockwise") {
          workspace.resetStopwatch()
          showingStopFeedback = false
        }
        .disabled(elapsed <= 0 && workspace.stopwatch.laps.isEmpty)
      }
      .frame(maxWidth: .infinity)
      .frame(height: 30)
      .liquidGroup()
    }
  }

  private func timerRuler(seconds: Int) -> some View {
    let motion: Animation? = motionAllowed ? .smooth(duration: 0.30, extraBounce: 0.04) : nil
    return TimerRuler(
      seconds: scrub?.rulerSeconds ?? Double(seconds), color: timerInk,
      engaged: scrub != nil || rulerFocused || scrollScrubbing
    )
    .contentShape(Rectangle())
    .gesture(
      DragGesture(minimumDistance: 2)
        .updating($isDragging) { _, active, _ in active = true }
        .onChanged { value in
          var adjustment = scrub ?? TimerScrub(seconds: workspace.timer.seconds(at: Date()))
          let changed = adjustment.update(translation: -value.translation.width)
          scrub = adjustment
          if changed { feedback(.timerStep) }
        }
        .onEnded { value in
          guard var adjustment = scrub else { return }
          let translation = -value.translation.width
          let destination =
            motionAllowed
            ? TimerAdjustment.releaseTranslation(
              translation, predicted: -value.predictedEndTranslation.width)
            : translation
          if adjustment.update(translation: destination) { feedback(.timerStep) }
          withAnimation(motion) {
            if adjustment.seconds != adjustment.initialSeconds {
              workspace.adjustTimer(remaining: adjustment.seconds)
            }
            scrub = nil
          }
        }
    )
    .onChange(of: isDragging) { _, active in
      if !active && !scrollScrubbing { scrub = nil }
    }
    .focusable()
    .focusEffectDisabled()
    .focused($rulerFocused)
    .onChange(of: rulerFocused) { _, focused in
      if focused { requestKeyboard() }
    }
    .onKeyPress(.leftArrow) {
      stepTimer(by: -TimerAdjustment.step)
      return .handled
    }
    .onKeyPress(.rightArrow) {
      stepTimer(by: TimerAdjustment.step)
      return .handled
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Time remaining")
    .accessibilityValue(
      Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds]))
    )
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: stepTimer(by: TimerAdjustment.step)
      case .decrement: stepTimer(by: -TimerAdjustment.step)
      @unknown default: break
      }
    }
  }

  private func handleScrollWheel(_ event: ScrollGestureEvent) {
    let settle: Animation? = motionAllowed ? .smooth(duration: 0.24, extraBounce: 0.04) : nil
    switch event {
    case .began(let dx, let dy, let precise):
      scrollSession.reset()
      scrollScrubbing = true
      var adjustment = TimerScrub(seconds: workspace.timer.seconds(at: Date()))
      let translation = scrollSession.advance(deltaX: dx, deltaY: dy, precise: precise)
      let changed = adjustment.update(translation: translation)
      scrub = adjustment
      if changed { feedback(.timerStep) }
    case .changed(let dx, let dy, let precise):
      var adjustment = scrub ?? TimerScrub(seconds: workspace.timer.seconds(at: Date()))
      if !scrollScrubbing {
        scrollSession.reset()
        scrollScrubbing = true
      }
      let translation = scrollSession.advance(deltaX: dx, deltaY: dy, precise: precise)
      let changed = adjustment.update(translation: translation)
      scrub = adjustment
      if changed { feedback(.timerStep) }
    case .ended:
      guard scrollScrubbing else { return }
      scrollScrubbing = false
      let adjustment = scrub
      withAnimation(settle) {
        if let adjustment, adjustment.seconds != adjustment.initialSeconds {
          workspace.adjustTimer(remaining: adjustment.seconds)
        }
        scrub = nil
      }
      scrollSession.reset()
    case .discrete(let dx, let dy, let precise):
      var session = TimerScrollSession()
      let translation = session.advance(deltaX: dx, deltaY: dy, precise: precise)
      let current = workspace.timer.seconds(at: Date())
      var adjustment = TimerScrub(seconds: current)
      guard adjustment.update(translation: translation), adjustment.seconds != current else {
        return
      }
      withAnimation(motionAllowed ? .spring(NotchMotion.micro) : nil) {
        workspace.adjustTimer(remaining: adjustment.seconds)
      }
      feedback(.timerStep)
    }
  }

  private var taskPanel: some View {
    VStack(alignment: .leading, spacing: 8) {
      if !workspace.tasks.isEmpty || workspace.completedFocusSessions > 0 {
        HStack(spacing: 6) {
          if workspace.completedFocusSessions > 0 {
            Text("\(workspace.completedFocusSessions) sessions")
              .font(.system(size: 10, weight: .medium, design: .monospaced))
              .foregroundStyle(Ink.secondary)
          }
          Spacer()
          if !workspace.tasks.isEmpty {
            Text("\(workspace.tasks.filter(\.done).count)/\(workspace.tasks.count) done")
              .font(.system(size: 10, design: .monospaced)).foregroundStyle(Ink.secondary)
          }
        }
      }
      if workspace.tasks.isEmpty {
        EmptyPane(
          icon: "checklist", title: "Plan your session", detail: "Add a task to get started.")
      } else {
        ScrollView {
          VStack(spacing: 3) {
            ForEach(workspace.tasks) { item in
              HStack(spacing: 5) {
                Toggle(
                  isOn: Binding(
                    get: { item.done },
                    set: { workspace.setTaskCompletion(item.id, done: $0) }
                  )
                ) {
                  Text(item.title).strikethrough(item.done).lineLimit(1)
                    .font(.system(size: 12))
                    .foregroundStyle(item.done ? Ink.secondary : Ink.text)
                }
                .toggleStyle(GlassChecklistStyle(tint: accent))
                GlyphButton(icon: "xmark", title: "Remove \(item.title)", size: 21) {
                  workspace.removeTask(item.id)
                }
              }
            }
          }
        }
      }
      HStack(spacing: 6) {
        GlassField(title: "New task", icon: "checkmark.circle", text: $task, submit: addTask)
        GlyphButton(icon: "plus", title: "Add task", color: accent, size: 24, action: addTask)
          .disabled(task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
  }

  private func stepTimer(by seconds: Int) {
    let current = workspace.timer.seconds(at: Date())
    let adjusted = TimerAdjustment.seconds(from: current, adding: seconds)
    guard adjusted != current else { return }
    withAnimation(motionAllowed ? .spring(NotchMotion.micro) : nil) {
      workspace.adjustTimer(remaining: adjusted)
    }
    feedback(.timerStep)
  }

  private func addTask() {
    workspace.addTask(task)
    task = ""
  }
}

private enum FocusToolMode: String, CaseIterable, Identifiable {
  case timer = "Timer"
  case stopwatch = "Stopwatch"

  var id: Self { self }
}
