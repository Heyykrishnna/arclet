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
  @ViewState private var dropTarget = false
  @ViewState private var headerDropTarget = false
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var accent: Color { workspace.accent.color(for: workspace.background.appearance) }

  private var pageAnimation: Animation? {
    workspace.animateTabChange && !workspace.reduceMotion && !systemReducedMotion
      ? .easeInOut(duration: workspace.motionProfile.fadeDuration) : nil
  }

  var body: some View {
    NotchSurface(
      layout: layout, background: workspace.background,
      progress: workspace.expanded ? 1 : 0, expanded: workspace.expanded,
      dropTarget: dropTarget, compact: compact, panel: expanded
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
            PlayerArt(artwork: workspace.media.artwork, tint: accent, size: 17)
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
          } else if workspace.showLive, workspace.timer.deadline != nil {
            Text(workspace.timerText).monospacedDigit().minimumScaleFactor(0.7)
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
    .padding(.bottom, 11)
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
      Text(workspace.day, format: .dateTime.weekday(.wide).day().month(.abbreviated))
        .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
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
  let compact: Compact
  let panel: Panel

  nonisolated var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  var body: some View {
    let phase = NotchPhase(progress: progress)
    let shell = ShellShape(hardware: layout.hardware, progress: phase.progress)
    let width = phase.width(from: layout.compactWidth, to: layout.width)
    let height = phase.height(from: layout.compactHeight, to: layout.height)
    ZStack(alignment: .top) {
      if expanded || phase.progress > 0 {
        panel
          .frame(width: layout.width, height: layout.height)
          .opacity(phase.panelOpacity)
          .offset(y: -10 * (1 - phase.progress))
          .allowsHitTesting(expanded)
          .accessibilityHidden(!expanded)
      }
      if !expanded || phase.progress < 1 {
        compact
          .frame(width: layout.compactWidth, height: layout.compactHeight)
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
      shell.stroke(
        .white.opacity(dropTarget ? 0.78 : rim * phase.progress), lineWidth: 1.5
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
