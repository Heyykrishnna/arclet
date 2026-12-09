import SwiftUI
import UniformTypeIdentifiers

struct OverlayView: View {
  let workspace: Workspace
  let layout: PanelLayout
  let chipAction: () -> Void
  let close: () -> Void
  var feedback: @MainActor @Sendable (NotchFeedback) -> Void = { _ in }
  var revealFileTargets: () -> Void = {}
  var requestKeyboard: @MainActor @Sendable () -> Void = {}
  var beginDrag: @MainActor @Sendable () -> Void = {}
  var endPullOpen: @MainActor @Sendable (Bool) -> Void = { _ in }
  var endPullClose: @MainActor @Sendable (Bool) -> Void = { _ in }
  var presentationChanged: () -> Void = {}
  var compactLyricsChanged: () -> Void = {}
  var showSettings: () -> Void = {}
  @ViewState private var dropTarget = false
  @ViewState private var headerDropTarget = false
  @ViewState private var pullingOpen = false
  @ViewState private var pullingClosed = false
  @ViewState private var crossedOpenThreshold = false
  @ViewState private var crossedCloseThreshold = false
  @ViewState private var grabberHover = false
  @ViewState private var chipHover = false
  @ViewState private var tabDirection = 1
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var accent: Color { workspace.accentColor(for: workspace.background.appearance) }
  private var compactAccent: Color { workspace.accentColor(for: .dark) }
  private var motionEnabled: Bool { !workspace.reduceMotion && !systemReducedMotion }

  private var pageAnimation: Animation? {
    workspace.animateTabChange && motionEnabled
      ? .spring(NotchMotion.page) : nil
  }

  private var compactSize: CGSize {
    layout.compactSize(
      showsPower: workspace.compactPower != nil, showsBottomRow: workspace.hasCompactBottomRow)
  }

  private var expandedSize: CGSize {
    layout.expandedSize(for: workspace.tab, media: workspace.mediaPresentation)
  }

  var body: some View {
    NotchSurface(
      layout: layout, compactSize: compactSize, expandedSize: expandedSize,
      background: workspace.background,
      progress: workspace.dragProgress ?? (workspace.expanded ? 1 : 0),
      expanded: workspace.expanded, dropTarget: dropTarget,
      powerHUD: workspace.compactPower,
      motionEnabled: motionEnabled, compact: compact, panel: expanded
    )
    .animation(
      motionEnabled && workspace.expanded ? .spring(NotchMotion.media) : nil, value: expandedSize
    )
    .onChange(of: expandedSize) { presentationChanged() }
    .onChange(of: workspace.compactLyrics != nil) { compactLyricsChanged() }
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
    Button(action: openCompactActivity) {
      VStack(spacing: 0) {
        compactChip
          .frame(width: workspace.compactLyrics == nil ? nil : layout.compactWidth)
          .frame(height: layout.compactHeight)
        if let notice = workspace.visibleCompactNotice {
          NotchNoticeRow(notice: notice, accent: compactAccent, now: Date())
            .transition(motionEnabled ? .offset(y: -7).combined(with: .opacity) : .identity)
        } else if !workspace.expanded, let lyrics = workspace.compactLyrics {
          CompactLyricsRow(track: lyrics.track, lines: lyrics.lines, motionEnabled: motionEnabled)
            .id(lyrics.track.signature)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .contentShape(ShellShape(hardware: layout.hardware, progress: 0))
    }

    .buttonStyle(SurfaceButton(restingGlass: false))
    .environment(\.colorScheme, .dark)
    .scaleEffect(motionEnabled && chipHover && !workspace.expanded ? 1.035 : 1)
    .animation(motionEnabled ? .spring(NotchMotion.micro) : nil, value: chipHover)
    .animation(motionEnabled ? .spring(NotchMotion.pill) : nil, value: compactSize)
    .onHover { chipHover = $0 }
    .accessibilityLabel(workspace.compactLyrics == nil ? "Open Arclet" : "Open Arclet lyrics")
    .accessibilityValue(workspace.visibleCompactNotice?.summary ?? "")
    .gesture(
      DragGesture(minimumDistance: 6, coordinateSpace: .global)
        .onChanged { value in
          guard !workspace.expanded, motionEnabled else { return }
          if !pullingOpen {
            pullingOpen = true
            crossedOpenThreshold = false
            feedback(.selection)
            beginDrag()
          }
          let travel = max(140, layout.height - layout.compactHeight)
          let progress = NotchDragPhysics.pullProgress(
            translationY: value.translation.height,
            maxTravel: travel,
            resistance: workspace.motionFriction.dragResistance)
          workspace.dragProgress = progress
          let velocityY = value.predictedEndTranslation.height - value.translation.height
          let shouldCommit = NotchDragPhysics.shouldCommitOpen(
            progress: progress, velocityY: velocityY)
          if shouldCommit && !crossedOpenThreshold {
            crossedOpenThreshold = true
            feedback(.snap)
          } else if !shouldCommit {
            crossedOpenThreshold = false
          }
        }
        .onEnded { value in
          guard pullingOpen else { return }
          pullingOpen = false
          crossedOpenThreshold = false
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
      if active {
        feedback(.dropTarget)
        revealFileTargets()
      }
    }
  }

  private func openCompactActivity() {
    switch workspace.visibleCompactNotice {
    case .calendar: workspace.select(.calendar, animated: false)
    case .audioRoute: workspace.select(.media, animated: false)
    case .sound, .brightness: workspace.select(.tools, tool: .controls, animated: false)
    case .lowBattery: break
    case nil:
      if workspace.compactLyrics != nil {
        workspace.select(.media, animated: false)
        workspace.mediaPresentation = .split
      }
    }
    chipAction()
  }

  private var compactChip: some View {
    HStack(spacing: 0) {
      Group {
        if let power = workspace.compactPower {
          PowerStatusLabel(power: power, motionEnabled: motionEnabled)
        } else if workspace.compactArtworkTrack != nil {
          PlayerArt(
            artwork: workspace.media.artwork ?? workspace.media.favicon,
            badge: workspace.media.artwork != nil ? workspace.media.favicon : nil,
            tint: workspace.media.albumTheme?.primary.color ?? compactAccent, size: 17)
        } else {
          ArcMark().stroke(
            compactAccent, style: StrokeStyle(lineWidth: 1.55, lineCap: .round)
          )
          .frame(width: 18, height: 15)
        }
      }.frame(maxWidth: .infinity)
      Color.clear.frame(width: layout.cutoutWidth)
      Group {
        if workspace.showLive, dropTarget {
          Image(systemName: "tray.and.arrow.down.fill")
        } else if workspace.visibleCompactNotice != nil {
          Color.clear.accessibilityHidden(true)
        } else {
          switch workspace.compactIndicator {
          case .power(let power):
            PowerChargeMeter(power: power, motionEnabled: motionEnabled)
          case .calendar(let upcoming):
            HStack(spacing: 2) {
              Image(systemName: "calendar").font(.system(size: 7.5, weight: .bold))
              Text(upcoming.compactLabel).monospacedDigit()
            }
            .minimumScaleFactor(0.68)
            .foregroundStyle(
              upcoming.event.join != nil
                ? Color(red: 1, green: 0.80, blue: 0.42) : compactAccent
            )
            .accessibilityLabel(
              "Next event \(upcoming.event.title) in \(upcoming.secondsRemaining) seconds")
          case .volume:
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
                    .fill(compactAccent)
                    .frame(
                      width: 18 * CGFloat(workspace.audio.muted ? 0 : workspace.audio.volume),
                      height: 3.5)
                }
            }
            .accessibilityLabel(
              workspace.audio.muted
                ? "Audio muted"
                : "Volume \(Int((workspace.audio.volume * 100).rounded())) percent")
          case .timer:
            Text(workspace.timerText).monospacedDigit().minimumScaleFactor(0.7)
          case .stopwatch:
            HStack(spacing: 2) {
              Image(systemName: "stopwatch").font(.system(size: 7.5, weight: .bold))
              Text(Workspace.clockText(Int(workspace.stopwatch.elapsed(at: workspace.date))))
                .monospacedDigit()
            }
            .minimumScaleFactor(0.68)
          case .playback(let track):
            PlaybackWave(
              track: track, theme: workspace.media.albumTheme, fallback: compactAccent,
              meter: workspace.media.meter, reactive: workspace.reactiveWave,
              paused: workspace.expanded
            )
            .frame(width: 15, height: 10)
          case nil:
            Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
          }
        }
      }
      .font(.system(size: 9, weight: .semibold))
      .foregroundStyle(compactAccent)
      .frame(maxWidth: .infinity)
    }
    .padding(.horizontal, layout.hardware ? 7 : 5)
  }

  private var expanded: some View {
    VStack(spacing: layout.sectionSpacing) {
      headerWithFileDrop
        .frame(height: PanelLayout.headerHeight)
      ZStack(alignment: .topLeading) {
        page(workspace.tab)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .id(workspace.tab)
          .transition(
            motionEnabled
              ? .asymmetric(
                insertion: .move(edge: tabDirection >= 0 ? .trailing : .leading)
                  .combined(with: .scale(scale: 0.972))
                  .combined(with: .opacity),
                removal: .move(edge: tabDirection >= 0 ? .leading : .trailing)
                  .combined(with: .scale(scale: 0.972))
                  .combined(with: .opacity)
              )
              : .opacity
          )
      }
      .frame(height: layout.contentHeight)
      .clipped()
      .animation(pageAnimation, value: workspace.tab)
      .onChange(of: workspace.tab) { previous, current in
        let all = WorkspaceTab.allCases
        let oldIndex = all.firstIndex(of: previous) ?? 0
        let newIndex = all.firstIndex(of: current) ?? 0
        tabDirection = newIndex >= oldIndex ? 1 : -1
      }
      footer
        .frame(height: PanelLayout.footerHeight)
    }
    .padding(.horizontal, layout.horizontalPadding)
    .padding(.top, layout.contentInset)
    .padding(.bottom, PanelLayout.bottomInset)
    .foregroundStyle(Ink.text)
    .overlay(alignment: .bottom) {
      if let notice = workspace.lowBatteryNotice {
        NotchNoticeRow(notice: notice, accent: compactAccent, now: Date())
          .frame(maxWidth: 306)
          .background(.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 12))
          .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
          .padding(.horizontal, layout.horizontalPadding)
          .padding(.bottom, PanelLayout.footerHeight + PanelLayout.bottomInset)
          .transition(motionEnabled ? .offset(y: 6).combined(with: .opacity) : .identity)
          .allowsHitTesting(false)
          .accessibilityAddTraits(.updatesFrequently)
      } else if let message = workspace.notification {
        Text(message)
          .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.text)
          .padding(.horizontal, 12).padding(.vertical, 7)
          .background(Ink.popover, in: Capsule())
          .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
          .padding(.bottom, 60)
          .transition(
            motionEnabled
              ? .move(edge: .bottom).combined(with: .scale(scale: 0.86)).combined(with: .opacity)
              : .opacity
          )
          .allowsHitTesting(false)
          .accessibilityAddTraits(.updatesFrequently)
      }
    }
    .animation(motionEnabled ? .spring(NotchMotion.micro) : nil, value: workspace.notification)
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
                crossedCloseThreshold = false
                feedback(.selection)
                beginDrag()
              }
              let travel = max(120, layout.height - layout.compactHeight)
              let progress = NotchDragPhysics.collapseProgress(
                translationY: value.translation.height,
                maxTravel: travel,
                resistance: workspace.motionFriction.dragResistance)
              workspace.dragProgress = progress
              let velocityY = value.predictedEndTranslation.height - value.translation.height
              let shouldCommit = NotchDragPhysics.shouldCommitClose(
                progress: progress, velocityY: velocityY)
              if shouldCommit && !crossedCloseThreshold {
                crossedCloseThreshold = true
                feedback(.snap)
              } else if !shouldCommit {
                crossedCloseThreshold = false
              }
            }
            .onEnded { value in
              guard pullingClosed else { return }
              pullingClosed = false
              crossedCloseThreshold = false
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
      if workspace.tab != .tools || workspace.tool != .controls {
        GlyphButton(
          icon: "slider.horizontal.3", title: "Open system controls", color: accent, size: 22
        ) {
          workspace.select(.tools, tool: .controls)
        }
      }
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
        .buttonStyle(SurfaceButton(restingGlass: false))
        .accessibilityLabel("Active timer \(workspace.timerText)")
      }
      Text(workspace.day, format: .dateTime.weekday(.wide).day().month(.abbreviated))
        .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
      Text(workspace.date, format: .dateTime.hour().minute())
        .font(.system(size: 11, weight: .medium, design: .monospaced))
        .foregroundStyle(Ink.text.opacity(0.82)).lineLimit(1)
      if let battery = workspace.battery {
        let powerActive = workspace.powerHUD != nil
        let powerTint: Color =
          if let power = workspace.powerHUD {
            power.connected
              ? Color(red: 0.28, green: 0.90, blue: 0.56)
              : Color(red: 1.0, green: 0.72, blue: 0.34)
          } else {
            battery.pluggedIn ? accent : Ink.secondary
          }
        HStack(spacing: 4) {
          Image(systemName: battery.symbol)
            .font(.system(size: 11))
            .symbolEffect(.bounce, value: battery.pluggedIn)
          if let power = workspace.powerHUD {
            Text(power.connected ? "Charging · \(power.percent)%" : "Battery · \(power.percent)%")
              .font(.system(size: 10, weight: .semibold)).monospacedDigit()
              .contentTransition(.numericText())
          } else {
            Text("\(battery.percent)%").font(.system(size: 10)).monospacedDigit()
              .contentTransition(.numericText())
          }
        }
        .foregroundStyle(powerTint)
        .padding(.horizontal, powerActive ? 7 : 0)
        .padding(.vertical, powerActive ? 3 : 0)
        .background(powerActive ? powerTint.opacity(0.14) : .clear, in: Capsule())
        .padding(.leading, 4)
        .animation(motionEnabled ? .spring(NotchMotion.micro) : nil, value: workspace.powerHUD)
        .accessibilityLabel(
          battery.pluggedIn
            ? "Charging, battery \(battery.percent) percent"
            : "Battery \(battery.percent) percent")
      }
      Rectangle().fill(Ink.line).frame(width: 1, height: 13).padding(.leading, 4)
      GlyphButton(icon: "gearshape", title: "Open Settings", size: 24, action: showSettings)
      GlyphButton(icon: "xmark", title: "Collapse Arclet", size: 24, action: close)
    }
  }

  private var footer: some View {
    SectionBar(
      selected: workspace.tab, accent: accent, sections: workspace.panelCustomization.dockTabs,
      showsLabels: workspace.panelCustomization.showsDockLabels
    ) { workspace.select($0) }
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
    }
  }
}

private struct NotchSurface<Compact: View, Panel: View>: View, Animatable {
  let layout: PanelLayout
  let compactSize: CGSize
  let expandedSize: CGSize
  let background: BackdropPreferences
  var progress: CGFloat
  let expanded: Bool
  let dropTarget: Bool
  let powerHUD: PowerHUDState?
  let motionEnabled: Bool
  let compact: Compact
  let panel: Panel

  nonisolated var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  var body: some View {
    let phase = NotchPhase(progress: progress)
    let overshoot = motionEnabled ? max(0, progress - 1) : 0
    let shell = ShellShape(hardware: layout.hardware, progress: min(1, phase.progress))
    let width = phase.width(from: compactSize.width, to: expandedSize.width)
    let height = phase.height(from: compactSize.height, to: expandedSize.height) + overshoot * 16
    ZStack(alignment: .top) {
      if expanded || phase.progress > 0 {
        panel
          .frame(width: expandedSize.width, height: expandedSize.height)
          .scaleEffect(
            motionEnabled ? phase.contentScale + overshoot * 0.024 : 1, anchor: .top
          )
          .opacity(phase.panelOpacity)
          .offset(y: motionEnabled ? phase.contentOffset : 0)
          .allowsHitTesting(expanded)
          .accessibilityHidden(!expanded)
      }
      if !expanded || phase.progress < 1 {
        compact
          .frame(width: compactSize.width, height: compactSize.height)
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
        hardware: layout.hardware, progress: phase.glassOpacity)
    }
    .clipShape(shell)
    .overlay {
      let pulse = motionEnabled ? phase.rimPulse : 0
      let isLiquid = background.style == .liquid
      let rim =
        isLiquid
        ? (background.systemIsDark ? 0.34 : 0.68)
        : background.style == .black ? 0.09 : 0.44
      let powerGlowColor: Color? =
        if let powerHUD, !expanded {
          powerHUD.connected
            ? Color(red: 0.28, green: 0.90, blue: 0.56)
            : Color(red: 1.0, green: 0.72, blue: 0.34)
        } else {
          nil
        }
      ZStack {
        if isLiquid {
          shell.stroke(
            LinearGradient(
              stops: [
                .init(
                  color: .white.opacity(
                    dropTarget ? 0.85 : min(0.92, rim * min(1, phase.progress) + pulse)),
                  location: 0),
                .init(
                  color: Color(red: 0.68, green: 0.84, blue: 1.0).opacity(
                    background.systemIsDark ? 0.14 : 0.32),
                  location: 0.46),
                .init(
                  color: .white.opacity(background.systemIsDark ? 0.18 : 0.42),
                  location: 1),
              ],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 1.4
          )
        } else {
          shell.stroke(
            .white.opacity(dropTarget ? 0.78 : min(0.85, rim * min(1, phase.progress) + pulse)),
            lineWidth: 1.5
          )
        }
        if let powerGlowColor {
          TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !motionEnabled)) { context in
            let wave =
              motionEnabled
              ? 0.42 + 0.36 * (0.5 + 0.5 * sin(context.date.timeIntervalSinceReferenceDate * 5.2))
              : 0.65
            shell.stroke(powerGlowColor.opacity(wave), lineWidth: 1.7)
          }
        }
      }
      .clipShape(shell)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
    .contentShape(shell)
  }
}

private struct PowerStatusLabel: View {
  let power: PowerHUDState
  let motionEnabled: Bool
  @ViewState private var appeared = false

  private var tint: Color {
    power.connected
      ? Color(red: 0.32, green: 0.92, blue: 0.58)
      : Color(red: 1.0, green: 0.72, blue: 0.34)
  }

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: power.connected ? "bolt.fill" : "bolt.slash.fill")
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(tint)
        .scaleEffect(appeared || !motionEnabled ? 1 : 0.45)
        .shadow(color: tint.opacity(0.65), radius: appeared ? 5 : 0)
      Text(power.connected ? "Charging" : "Battery")
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(.white.opacity(0.92))
        .lineLimit(1)
    }
    .opacity(appeared || !motionEnabled ? 1 : 0)
    .onAppear {
      if motionEnabled {
        withAnimation(.spring(NotchMotion.micro)) { appeared = true }
      }
    }
    .onChange(of: power.id) {
      appeared = false
      if motionEnabled {
        withAnimation(.spring(NotchMotion.micro)) { appeared = true }
      } else {
        appeared = true
      }
    }
    .accessibilityHidden(true)
  }
}

private struct PowerChargeMeter: View {
  let power: PowerHUDState
  let motionEnabled: Bool
  @ViewState private var fill: CGFloat = 0

  private var tint: Color {
    power.connected
      ? Color(red: 0.32, green: 0.92, blue: 0.58)
      : Color(red: 1.0, green: 0.72, blue: 0.34)
  }

  private var targetFill: CGFloat {
    CGFloat(min(100, max(0, power.percent))) / 100
  }

  var body: some View {
    HStack(spacing: 4) {
      ZStack {
        Circle()
          .stroke(Color.white.opacity(0.20), lineWidth: 2)
        Circle()
          .trim(from: 0, to: motionEnabled ? fill : targetFill)
          .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
          .rotationEffect(.degrees(-90))
      }
      .frame(width: 12, height: 12)
      Text("\(power.percent)%")
        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
        .foregroundStyle(tint)
        .contentTransition(.numericText())
    }
    .onAppear {
      animateFill()
    }
    .onChange(of: power.id) {
      animateFill()
    }
    .accessibilityLabel(
      power.connected
        ? "Charger connected, \(power.percent) percent"
        : "Charger disconnected, \(power.percent) percent")
  }

  private func animateFill() {
    guard motionEnabled else {
      fill = targetFill
      return
    }
    fill = power.connected ? 0.02 : min(1, targetFill + 0.08)
    withAnimation(.spring(NotchMotion.pill)) {
      fill = targetFill
    }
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
