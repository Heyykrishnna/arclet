import SwiftUI
import UniformTypeIdentifiers

struct OverlayView: View {
  let workspace: Workspace
  let layout: PanelLayout
  let chipAction: () -> Void
  let close: () -> Void
  let pin: () -> Void
  var feedback: @MainActor @Sendable (NotchFeedback) -> Void = { _ in }
  var revealFileTargets: () -> Void = {}
  var requestKeyboard: @MainActor @Sendable () -> Void = {}
  var beginDrag: @MainActor @Sendable () -> Void = {}
  var endPullOpen: @MainActor @Sendable (Bool) -> Void = { _ in }
  var endPullClose: @MainActor @Sendable (Bool) -> Void = { _ in }
  @ViewState private var dropTarget = false
  @ViewState private var headerDropTarget = false
  @ViewState private var pullingOpen = false
  @ViewState private var pullingClosed = false
  @ViewState private var grabberHover = false
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var accent: Color { workspace.accent.color(for: workspace.background.appearance) }
  private var motionEnabled: Bool { !workspace.reduceMotion && !systemReducedMotion }

  private var pageAnimation: Animation? {
    workspace.animateTabChange && motionEnabled
      ? .easeInOut(duration: workspace.motionProfile.fadeDuration) : nil
  }

  var body: some View {
    NotchSurface(
      layout: layout, background: workspace.background,
      progress: workspace.dragProgress ?? (workspace.expanded ? 1 : 0),
      expanded: workspace.expanded, dropTarget: dropTarget,
      motionEnabled: motionEnabled, compact: compact, panel: expanded
    )
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .preferredColorScheme(workspace.background.appearance)
    .environment(\.colorScheme, workspace.background.appearance)
    .environment(\.notchFeedback, feedback)
    .environment(\.notchRequestKeyboard, requestKeyboard)
    .environment(\.notchGlassFinish, workspace.surface)
    .environment(\.notchReducedMotion, workspace.reduceMotion)
    .tint(accent)
    .environment(\.notchPopoverChanged) { workspace.popoverOpen = $0 }
  }

  private var compact: some View {
    Button(action: chipAction) {
      HStack(spacing: 0) {
        Group {
          if workspace.showLive, workspace.media.track != nil {
            PlayerArt(
              artwork: workspace.media.artwork ?? workspace.media.favicon,
              badge: workspace.media.artwork != nil ? workspace.media.favicon : nil,
              tint: workspace.media.albumTheme?.primary.color ?? accent, size: 17)
          } else {
            ArcMark().stroke(
              workspace.accent.color, style: StrokeStyle(lineWidth: 1.55, lineCap: .round)
            )
            .frame(width: 18, height: 15)
          }
        }.frame(maxWidth: .infinity)
        Color.clear.frame(width: layout.cutoutWidth)
        Group {
          if workspace.showLive, dropTarget {
            Image(systemName: "tray.and.arrow.down.fill")
          } else if workspace.showLive, let upcoming = workspace.upcomingEventCountdown {
            HStack(spacing: 2) {
              Image(systemName: "calendar").font(.system(size: 7.5, weight: .bold))
              Text(Workspace.clockText(upcoming.secondsRemaining)).monospacedDigit()
            }
            .minimumScaleFactor(0.68)
            .foregroundStyle(
              upcoming.event.join != nil
                ? Color(red: 1, green: 0.80, blue: 0.42) : workspace.accent.color
            )
            .accessibilityLabel(
              "Next event \(upcoming.event.title) in \(upcoming.secondsRemaining) seconds")
          } else if workspace.showLive, workspace.volumeHUDVisible,
            workspace.audio.volumeControlSupported
          {
            HStack(spacing: 3) {
              Image(
                systemName: workspace.audio.muted || workspace.audio.volume < 0.01
                  ? "speaker.slash.fill" : "speaker.wave.2.fill"
              )
              .font(.system(size: 8, weight: .semibold))
              Capsule()
                .fill(Color.white.opacity(0.22))
                .frame(width: 18, height: 3.5)
                .overlay(alignment: .leading) {
                  Capsule()
                    .fill(workspace.accent.color)
                    .frame(
                      width: 18 * CGFloat(workspace.audio.muted ? 0 : workspace.audio.volume),
                      height: 3.5)
                }
            }
            .accessibilityLabel(
              workspace.audio.muted
                ? "Audio muted" : "Volume \(Int((workspace.audio.volume * 100).rounded())) percent")
          } else if workspace.showLive, workspace.timer.deadline != nil {
            Text(workspace.timerText).monospacedDigit().minimumScaleFactor(0.7)
          } else if workspace.showLive, workspace.stopwatch.running {
            HStack(spacing: 2) {
              Image(systemName: "stopwatch").font(.system(size: 7.5, weight: .bold))
              Text(Workspace.clockText(Int(workspace.stopwatch.elapsed(at: workspace.date))))
                .monospacedDigit()
            }
            .minimumScaleFactor(0.68)
          } else if workspace.showLive, let track = workspace.media.track, track.playing {
            CompactPlaybackWave(
              track: track, theme: workspace.media.albumTheme, fallback: workspace.accent.color,
              meter: workspace.media.meter, reactive: workspace.reactiveWave,
              paused: workspace.expanded)
          } else {
            Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
          }
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(workspace.accent.color)
        .frame(maxWidth: .infinity)
      }
      .padding(.horizontal, layout.hardware ? 7 : 5)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(ShellShape(hardware: layout.hardware, progress: 0))
    }
    .buttonStyle(.plain)
    .environment(\.colorScheme, .dark)
    .accessibilityLabel("Open Arclet")
    .gesture(
      DragGesture(minimumDistance: 6, coordinateSpace: .global)
        .onChanged { value in
          guard !workspace.expanded, motionEnabled else { return }
          if !pullingOpen {
            pullingOpen = true
            beginDrag()
          }
          let progress = NotchDragPhysics.pullProgress(
            translationY: value.translation.height,
            maxTravel: max(140, layout.height - layout.compactHeight),
            resistance: workspace.motionFriction.dragResistance)
          workspace.dragProgress = progress
        }
        .onEnded { value in
          guard pullingOpen else { return }
          pullingOpen = false
          let progress = NotchDragPhysics.pullProgress(
            translationY: value.translation.height,
            maxTravel: max(140, layout.height - layout.compactHeight),
            resistance: workspace.motionFriction.dragResistance)
          let velocityY = value.predictedEndTranslation.height - value.translation.height
          endPullOpen(NotchDragPhysics.shouldCommitOpen(progress: progress, velocityY: velocityY))
        }
    )
    .onDrop(of: [UTType.fileURL], isTargeted: $dropTarget) { providers in
      FileDrop.accept(providers) { files in
        revealFileTargets()
        workspace.receiveFiles(files, at: .store)
      }
    }
    .onChange(of: dropTarget) { _, active in
      if active { revealFileTargets() }
    }
  }

  private var expanded: some View {
    VStack(spacing: 8) {
      headerWithFileDrop
      ZStack {
        page(workspace.tab)
          .id(workspace.tab)
          .transition(.opacity)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .animation(pageAnimation, value: workspace.tab)
      footer
    }
    .padding(.horizontal, 24)
    .padding(.top, layout.contentInset)
    .padding(.bottom, 10)
    .foregroundStyle(Ink.text)
    .overlay(alignment: .bottom) {
      if let message = workspace.notification {
        Text(message)
          .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.text)
          .padding(.horizontal, 12).padding(.vertical, 7)
          .background(Ink.popover, in: Capsule())
          .padding(.bottom, 60)
          .allowsHitTesting(false)
          .accessibilityAddTraits(.updatesFrequently)
      }
    }
    .overlay(alignment: .bottom) {
      Capsule()
        .fill(Ink.secondary.opacity(grabberHover || pullingClosed ? 0.52 : 0.24))
        .frame(width: grabberHover || pullingClosed ? 42 : 30, height: 3)
        .padding(.bottom, 4)
        .frame(width: 96, height: 14, alignment: .bottom)
        .contentShape(Rectangle())
        .animation(
          motionEnabled ? .spring(NotchMotion.micro) : nil, value: grabberHover || pullingClosed
        )
        .onHover { grabberHover = $0 }
        .gesture(
          DragGesture(minimumDistance: 5, coordinateSpace: .global)
            .onChanged { value in
              guard workspace.expanded, motionEnabled else { return }
              if !pullingClosed {
                pullingClosed = true
                beginDrag()
              }
              workspace.dragProgress = NotchDragPhysics.collapseProgress(
                translationY: value.translation.height,
                maxTravel: max(120, layout.height - layout.compactHeight),
                resistance: workspace.motionFriction.dragResistance)
            }
            .onEnded { value in
              guard pullingClosed else { return }
              pullingClosed = false
              let progress = NotchDragPhysics.collapseProgress(
                translationY: value.translation.height,
                maxTravel: max(120, layout.height - layout.compactHeight),
                resistance: workspace.motionFriction.dragResistance)
              let velocityY = value.predictedEndTranslation.height - value.translation.height
              endPullClose(
                NotchDragPhysics.shouldCommitClose(progress: progress, velocityY: velocityY))
            }
        )
        .accessibilityHidden(true)
    }
  }

  @ViewBuilder private var headerWithFileDrop: some View {
    if workspace.tab == .shelf {
      header
    } else {
      header
        .contentShape(Rectangle())
        .onDrop(of: [UTType.fileURL], isTargeted: $headerDropTarget) { providers in
          FileDrop.accept(providers) { files in
            revealFileTargets()
            workspace.receiveFiles(files, at: .store)
          }
        }
        .onChange(of: headerDropTarget) { _, active in
          if active { revealFileTargets() }
        }
    }
  }

  private var header: some View {
    HStack(spacing: 8) {
      ArcMark().stroke(accent, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        .frame(width: 23, height: 20).accessibilityHidden(true)
      Text("Arclet").font(.system(size: 19, weight: .semibold)).tracking(-0.6)
      Spacer()
      if workspace.timer.deadline != nil, workspace.tab != .focus {
        Button {
          workspace.select(.focus)
        } label: {
          HStack(spacing: 4) {
            Circle().fill(accent).frame(width: 5, height: 5)
            Text(workspace.timerText)
              .font(.system(size: 10, weight: .semibold, design: .monospaced))
          }
          .padding(.horizontal, 7).padding(.vertical, 3)
          .background(accent.opacity(0.12), in: Capsule())
          .foregroundStyle(accent)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Active timer \(workspace.timerText)")
      }
      Text(workspace.day, format: .dateTime.weekday(.wide).day().month(.abbreviated))
        .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
      Text(workspace.date, format: .dateTime.hour().minute())
        .font(.system(size: 11, weight: .medium, design: .monospaced))
        .foregroundStyle(Ink.text.opacity(0.82)).lineLimit(1)
      if let battery = workspace.battery {
        HStack(spacing: 4) {
          Image(systemName: battery.symbol).font(.system(size: 11))
          Text("\(battery.percent)%").font(.system(size: 10)).monospacedDigit()
        }
        .foregroundStyle(battery.charging ? accent : Ink.secondary)
        .padding(.leading, 4)
        .accessibilityLabel("Battery \(battery.percent) percent")
      }
      Rectangle().fill(Ink.line).frame(width: 1, height: 13).padding(.leading, 4)
      GlyphButton(
        icon: workspace.pinned ? "pin.fill" : "pin",
        title: workspace.pinned ? "Unpin panel" : "Pin panel",
        color: workspace.pinned ? accent : Ink.secondary, size: 24, action: pin)
      GlyphButton(icon: "xmark", title: "Collapse Arclet", size: 24, action: close)
    }
    .frame(height: 25)
  }

  private var footer: some View {
    VStack(spacing: 6) {
      Rectangle().fill(Ink.line).frame(height: 1)
      SectionBar(selected: workspace.tab, accent: accent) { workspace.select($0) }
    }
  }

  @ViewBuilder private func page(_ tab: WorkspaceTab) -> some View {
    switch tab {
    case .home: HomePage(workspace: workspace, accent: accent)
    case .media: MediaPage(workspace: workspace, accent: accent)
    case .calendar: AgendaPage(agenda: workspace.agenda, accent: accent)
    case .focus: FocusPage(workspace: workspace, accent: accent)
    case .shelf: ShelfPage(workspace: workspace, accent: accent)
    case .tools: ToolsPage(workspace: workspace, accent: accent)
    case .agents: AgentsPage(controller: workspace.agentUsage, accent: accent, copy: workspace.copy)
    case .settings: SettingsPage(workspace: workspace, accent: accent, hardware: layout.hardware)
    }
  }
}

private struct NotchSurface<Compact: View, Panel: View>: View, Animatable {
  let layout: PanelLayout
  let background: BackdropPreferences
  var progress: CGFloat
  let expanded: Bool
  let dropTarget: Bool
  let motionEnabled: Bool
  let compact: Compact
  let panel: Panel

  nonisolated var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  var body: some View {
    let phase = NotchPhase(progress: progress)
    let shell = ShellShape(hardware: layout.hardware, progress: min(1, phase.progress))
    let width = phase.width(from: layout.compactWidth, to: layout.width)
    let height = phase.height(from: layout.compactHeight, to: layout.height)
    ZStack(alignment: .top) {
      if expanded || phase.progress > 0 {
        panel
          .frame(width: layout.width, height: layout.height)
          .scaleEffect(motionEnabled ? phase.contentScale : 1, anchor: .top)
          .blur(radius: motionEnabled ? phase.contentBlur : 0)
          .opacity(phase.panelOpacity)
          .offset(y: motionEnabled ? phase.contentOffset : 0)
          .allowsHitTesting(expanded)
          .accessibilityHidden(!expanded)
      }
      if !expanded || phase.progress < 1 {
        compact
          .frame(width: layout.compactWidth, height: layout.compactHeight)
          .scaleEffect(motionEnabled ? phase.chipScale : 1)
          .opacity(phase.chipOpacity)
          .allowsHitTesting(!expanded)
          .accessibilityHidden(expanded)
      }
    }
    .frame(width: width, height: height, alignment: Alignment(horizontal: .center, vertical: .top))
    .background(alignment: .top) {
      PanelBackdrop(
        background: background, width: layout.width, height: layout.height,
        progress: phase.glassOpacity)
    }
    .clipShape(shell)
    .overlay {
      let rim = background.style == .black ? 0.09 : 0.44
      let pulse = motionEnabled ? phase.rimPulse : 0
      shell.stroke(
        .white.opacity(dropTarget ? 0.78 : min(0.85, rim * min(1, phase.progress) + pulse)),
        lineWidth: 1.5
      )
      .clipShape(shell)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
    .contentShape(shell)
  }
}

private struct NotchWindowGlassEnabled: EnvironmentKey {
  static let defaultValue = true
}

private struct NotchPopoverChanged: EnvironmentKey {
  static let defaultValue: @MainActor @Sendable (Bool) -> Void = { _ in }
}

extension EnvironmentValues {
  var notchWindowGlassEnabled: Bool {
    get { self[NotchWindowGlassEnabled.self] }
    set { self[NotchWindowGlassEnabled.self] = newValue }
  }

  var notchPopoverChanged: @MainActor @Sendable (Bool) -> Void {
    get { self[NotchPopoverChanged.self] }
    set { self[NotchPopoverChanged.self] = newValue }
  }
}
