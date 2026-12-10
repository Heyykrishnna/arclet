import AppKit
import Carbon.HIToolbox
import EventKit
import Observation
import SwiftUI

@MainActor
@Observable
final class PanelLayout {
  static let headerHeight: CGFloat = 26
  static let footerHeight: CGFloat = 37
  static let bottomInset: CGFloat = 12
  static let noticeHeight: CGFloat = 36

  var width: CGFloat = PanelDensity.standard.width
  var height: CGFloat = PanelDensity.standard.height
  var compactWidth: CGFloat = 150
  var cutoutWidth: CGFloat = 80
  var compactHeight: CGFloat = 30
  var minimumCompactHeight: CGFloat = 30
  var horizontalPadding: CGFloat = 24
  var sectionSpacing: CGFloat = 8
  var contentInset: CGFloat = 29
  var hardware = false

  var contentHeight: CGFloat {
    max(
      0,
      height - contentInset - Self.headerHeight - Self.footerHeight
        - 2 * sectionSpacing - Self.bottomInset)
  }

  func expandedSize(for tab: WorkspaceTab, media: MediaPresentation) -> CGSize {
    let mediaPlayer = tab == .media && media == .player
    let expandedWidth = mediaPlayer ? min(width, max(compactWidth, 490, width - 190)) : width
    return CGSize(width: expandedWidth, height: height)
  }

  func compactSize(showsPower: Bool, showsBottomRow: Bool = false) -> CGSize {
    let width = max(compactWidth + (showsPower ? 68 : 0), showsBottomRow ? 306 : 0)
    return CGSize(
      width: min(self.width, width),
      height: min(height, compactHeight + (showsBottomRow ? Self.noticeHeight : 0)))
  }

  func update(
    _ geometry: NotchGeometry, density: PanelDensity,
    dimensions: PanelDimensions = PanelDimensions()
  ) {
    let requested = dimensions.expandedSize(for: density)
    let width = min(requested.width, max(1, geometry.screen.width - 12))
    let height = min(requested.height, max(1, geometry.screen.height - geometry.topInset))
    let compactWidth = min((geometry.cutoutWidth ?? 74) + 2 * dimensions[.compactSideRoom], width)
    let cutoutWidth = geometry.cutoutWidth ?? 52
    let compactHeight = min(height, geometry.compactHeight + dimensions[.compactExtension])
    let contentInset = geometry.cutoutWidth == nil ? 12 : geometry.compactHeight + 3
    let padding = min(dimensions[.padding], width / 4)
    if self.width != width { self.width = width }
    if self.height != height { self.height = height }
    if self.compactWidth != compactWidth { self.compactWidth = compactWidth }
    if self.cutoutWidth != cutoutWidth { self.cutoutWidth = cutoutWidth }
    if self.compactHeight != compactHeight { self.compactHeight = compactHeight }
    if minimumCompactHeight != geometry.compactHeight {
      minimumCompactHeight = geometry.compactHeight
    }
    if horizontalPadding != padding { horizontalPadding = padding }
    if sectionSpacing != dimensions[.sectionSpacing] {
      sectionSpacing = dimensions[.sectionSpacing]
    }
    if self.contentInset != contentInset { self.contentInset = contentInset }
    if hardware != (geometry.cutoutWidth != nil) { hardware = geometry.cutoutWidth != nil }
  }
}

final class NotchPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown, !isKeyWindow { makeKey() }
    super.sendEvent(event)
  }

  init(view: NSView) {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    isFloatingPanel = true
    becomesKeyOnlyIfNeeded = false
    hidesOnDeactivate = false
    isMovable = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    acceptsMouseMovedEvents = true
    level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    contentView = view
    setAccessibilityLabel("Arclet notch")
  }
}

@MainActor
final class OverlayController {
  enum OpenSource {
    case passive, pointer, command
  }

  let workspace: Workspace
  let layout = PanelLayout()
  private var geometry: NotchGeometry?
  private let haptics = NotchHaptics()
  private var pendingOpen: UUID?
  private var pendingCollapse: UUID?
  private var hover = NotchHover()
  private var cursorTimer: Timer?
  private var refreshTimer: Timer?
  private var appTimer: Timer?
  private var localEvents: Any?
  private var globalPointerEvents: Any?
  private var eventHandler: EventHandlerRef?
  private var hotKey: EventHotKeyRef?
  private var panel: NotchPanel?
  private var settingsWindow: SettingsWindowController?
  private var floatingPlayer: FloatingPlayerController?
  private lazy var lockScreenPlayer = LockScreenPlayerController(workspace: workspace)
  private var displayObservers: [NSObjectProtocol] = []
  private var waveRequested = false
  private var lastDisplayID = 0
  private var lastOffset = 0.0
  private var lastDensity: PanelDensity = .standard
  private var lastDimensions = PanelDimensions()
  private var lastBackdropStyle: BackdropStyle = .liquid
  private var lastSystemIsDark = true
  private var pendingDragCollapse: UUID?
  private var agendaRefreshTick = 0
  private var mediaRefreshTick = 0
  private var lastUpcomingEventID: String?
  private var batteryMonitor: BatteryMonitor?
  private var lowBatteryAlerts = LowBatteryAlerts()
  private var lowBatteryTask: Task<Void, Never>?
  private var presentationResizeTask: Task<Void, Never>?
  private var powerHUDTask: Task<Void, Never>?
  private var pendingPowerCollapse: UUID?
  private var noticeTask: Task<Void, Never>?
  private var lastReminderID: String?
  private var currentScreenID: Int?

  init(workspace: Workspace) {
    self.workspace = workspace
    let hosting = NSHostingView(
      rootView: OverlayView(
        workspace: workspace, layout: layout,
        chipAction: { [weak self] in self?.open(.pointer) },
        close: { [weak self] in self?.close() },
        feedback: { [weak self] in self?.sendFeedback($0) },
        revealFileTargets: { [weak self] in self?.revealFileTargets() },
        requestKeyboard: { [weak self] in self?.requestKeyboard() },
        beginDrag: { [weak self] in self?.beginInteractiveDrag() },
        endPullOpen: { [weak self] commit in self?.endPullOpen(commit: commit) },
        endPullClose: { [weak self] commit in self?.endPullClose(commit: commit) },
        presentationChanged: { [weak self] in self?.resizePresentation() },
        compactLyricsChanged: { [weak self] in self?.resizeCompactLyrics() },
        showSettings: { [weak self] in self?.openSettings() }
      ))
    hosting.sizingOptions = []
    panel = NotchPanel(view: hosting)
  }

  func start() {
    updateDisplay()
    workspace.onFloatingPlayerChanged = { [weak self] in self?.setFloatingPlayerVisible($0) }
    workspace.refresh()
    lockScreenPlayer.start()
    workspace.audio.onOutputChanged = { [weak self] output in
      guard let self, workspace.showsCompact(.bluetooth) else { return }
      showCompactNotice(.audioRoute(output))
    }
    workspace.onSoundChanged = { [weak self] in
      guard let self, workspace.showsCompact(.volume) else { return }
      showCompactNotice(.sound(workspace.audio.volume, muted: workspace.audio.muted))
    }
    workspace.audio.start()
    workspace.systemMonitor.start()
    Task {
      await workspace.agentUsage.refreshLocal()
      await workspace.agentUsage.refreshAccount()
    }
    batteryMonitor = BatteryMonitor { [weak self] status, transition in
      self?.handlePowerChange(status: status, transition: transition)
    }
    batteryMonitor?.start()
    registerShortcut()
    let center = NotificationCenter.default
    displayObservers.append(
      center.addObserver(
        forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
      ) { [weak self] _ in Task { @MainActor in self?.updateDisplay() } })
    displayObservers.append(
      center.addObserver(
        forName: .EKEventStoreChanged, object: nil, queue: .main
      ) { [weak self] _ in Task { @MainActor in self?.workspace.agenda.refreshAccess() } })
    startMonitoringPointer()
    cursorTimer = repeating(1.0 / 30) { [weak self] in self?.pollPointer() }
    appTimer = repeating(0.5) { [weak self] in
      guard let self else { return }
      lockScreenPlayer.refresh()
      workspace.tick()
      workspace.appAudioMixer.refresh(output: workspace.audio.selected)
      if workspace.showLive, let upcoming = workspace.upcomingEventCountdown {
        if lastUpcomingEventID != upcoming.event.id {
          lastUpcomingEventID = upcoming.event.id
          sendFeedback(.selection)
        }
      } else {
        lastUpcomingEventID = nil
      }
      updateAccessories()
      updateWave()
      if pendingOpen == nil, pendingCollapse == nil, needsFastMediaRefresh {
        mediaRefreshTick += 1
        if mediaRefreshTick >= 3 {
          mediaRefreshTick = 0
          workspace.media.refresh()
        }
      } else {
        mediaRefreshTick = 0
      }
    }
    refreshTimer = repeating(3) { [weak self] in
      guard let self else { return }
      if pendingOpen == nil, pendingCollapse == nil, !needsFastMediaRefresh,
        workspace.expanded
          || (workspace.showLive || workspace.floatingPlayerVisible) && workspace.media.shouldPoll
      {
        workspace.media.refresh()
      }
      agendaRefreshTick += 1
      if agendaRefreshTick >= 20 {
        agendaRefreshTick = 0
        if workspace.agenda.authorized { workspace.agenda.refresh() }
      }
      if pendingOpen == nil { batteryMonitor?.refresh() }
    }
  }

  private var needsFastMediaRefresh: Bool {
    if lockScreenPlayer.needsPlaybackUpdates { return workspace.media.shouldPoll }
    if workspace.expanded && (workspace.tab == .media || workspace.tab == .home) { return true }
    return workspace.media.track?.playing == true
      && (workspace.floatingPlayerVisible
        || (!workspace.expanded && workspace.compactLyrics != nil))
  }

  func stop() {
    cursorTimer?.invalidate()
    appTimer?.invalidate()
    refreshTimer?.invalidate()
    powerHUDTask?.cancel()
    presentationResizeTask?.cancel()
    noticeTask?.cancel()
    batteryMonitor?.stop()
    lowBatteryTask?.cancel()
    pendingOpen = nil
    displayObservers.forEach(NotificationCenter.default.removeObserver)
    if let localEvents { NSEvent.removeMonitor(localEvents) }
    if let globalPointerEvents { NSEvent.removeMonitor(globalPointerEvents) }
    if let hotKey { UnregisterEventHotKey(hotKey) }
    if let eventHandler { RemoveEventHandler(eventHandler) }
    workspace.appAudioMixer.stop()
    workspace.audio.stop()
    workspace.systemMonitor.stop()
    workspace.media.meter.update(
      enabled: false, player: nil, at: ProcessInfo.processInfo.systemUptime)
    workspace.stopCapture()
    settingsWindow?.close()
    floatingPlayer?.hide()
    lockScreenPlayer.stop()
    panel?.orderOut(nil)
  }

  func toggle() {
    if workspace.expanded { close() } else { open(.command) }
  }

  func toggleFloatingPlayer() { workspace.floatingPlayerVisible.toggle() }

  var floatingPlayerVisible: Bool { workspace.floatingPlayerVisible }

  private func setFloatingPlayerVisible(_ visible: Bool) {
    if visible {
      if floatingPlayer == nil { floatingPlayer = FloatingPlayerController(workspace: workspace) }
      floatingPlayer?.show()
      workspace.media.refresh()
    } else {
      floatingPlayer?.hide()
    }
  }

  func openSettings() {
    close()
    if settingsWindow == nil {
      settingsWindow = SettingsWindowController(
        workspace: workspace, layout: layout,
        feedback: { [weak self] in self?.sendFeedback($0) },
        openFeature: { [weak self] tab, tool in
          guard let self else { return }
          settingsWindow?.close()
          workspace.select(tab, tool: tool, animated: false)
          open(.command)
        },
        quit: { NSApp.terminate(nil) })
    }
    settingsWindow?.present()
  }

  func open(_ source: OpenSource) {
    guard let panel, geometry != nil else { return }
    pendingCollapse = nil
    pendingDragCollapse = nil
    if !workspace.expanded {
      hover.opened(waitingForPointer: source == .command)
      let transition = UUID()
      pendingOpen = transition
      workspace.date = Date()
      applyFrame(expanded: true, display: false)
      noticeTask?.cancel()
      withAnimation(openMotion, completionCriteria: .removed) {
        workspace.compactNotice = nil
        workspace.dragProgress = nil
        workspace.expanded = true
      } completion: { [weak self] in
        DispatchQueue.main.async {
          guard let self, self.pendingOpen == transition, self.workspace.expanded else { return }
          self.pendingOpen = nil
          self.workspace.refresh()
        }
      }
      updateWave()
      sendFeedback(.open)
    } else {
      hover.resetExit()
      if workspace.dragProgress != nil {
        withAnimation(openMotion) {
          workspace.dragProgress = nil
        }
      }
    }
    let focus = source != .passive
    if focus || !panel.isVisible { panel.orderFrontRegardless() }
    if focus { panel.makeKey() }
  }

  func close(hoverInitiated: Bool = false) {
    guard workspace.expanded else { return }
    hover.closed(manually: !hoverInitiated)
    workspace.pinned = false
    presentationResizeTask?.cancel()
    workspace.popoverOpen = false
    workspace.stopCapture()
    pendingOpen = nil
    pendingDragCollapse = nil
    panel?.makeFirstResponder(nil)
    panel?.resignKey()
    let transition = UUID()
    pendingCollapse = transition
    withAnimation(closeMotion, completionCriteria: .removed) {
      workspace.dragProgress = nil
      workspace.expanded = false
    } completion: { [weak self] in
      guard let self, self.pendingCollapse == transition, !self.workspace.expanded,
        self.workspace.dragProgress == nil
      else { return }
      self.applyFrame(expanded: false)
      self.pendingCollapse = nil
      self.workspace.mediaPresentation = .player
    }
    sendFeedback(.close)
  }

  private var openMotion: Animation? {
    let reduced =
      workspace.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    return reduced
      ? nil
      : .spring(workspace.motionProfile.openSpring(friction: workspace.motionFriction))
  }

  private var closeMotion: Animation? {
    let reduced =
      workspace.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    return reduced
      ? nil
      : .spring(workspace.motionProfile.closeSpring(friction: workspace.motionFriction))
  }

  private func beginInteractiveDrag() {
    guard geometry != nil else { return }
    pendingCollapse = nil
    pendingDragCollapse = nil
    if !workspace.expanded {
      applyFrame(expanded: true, display: false)
    }
  }

  private func endPullOpen(commit: Bool) {
    if commit {
      open(.pointer)
      return
    }
    let transition = UUID()
    pendingDragCollapse = transition
    withAnimation(closeMotion, completionCriteria: .removed) {
      workspace.dragProgress = nil
    } completion: { [weak self] in
      guard let self, self.pendingDragCollapse == transition, !self.workspace.expanded,
        self.pendingOpen == nil, self.workspace.dragProgress == nil
      else { return }
      self.applyFrame(expanded: false)
      self.pendingDragCollapse = nil
    }
  }

  private func endPullClose(commit: Bool) {
    if commit {
      close()
      return
    }
    withAnimation(openMotion) {
      workspace.dragProgress = nil
    }
  }

  private func requestKeyboard() {
    guard workspace.expanded, let panel else { return }
    if !NSApp.isActive { NSApp.activate() }
    if !panel.isKeyWindow { panel.makeKeyAndOrderFront(nil) }
  }

  private func sendFeedback(_ feedback: NotchFeedback) {
    haptics.send(
      feedback, enabled: workspace.trackpadFeedback, at: ProcessInfo.processInfo.systemUptime)
  }

  private func updateWave() {
    let track = workspace.media.track
    let compactWaveVisible =
      if !workspace.expanded, case .playback = workspace.compactIndicator { true } else { false }
    let mediaWaveVisible =
      workspace.expanded && workspace.tab == .media && workspace.mediaPresentation != .focused
    let enabled =
      workspace.reactiveWave && !workspace.reduceMotion
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      && track?.playing == true && (compactWaveVisible || mediaWaveVisible)
    guard enabled || waveRequested else { return }
    waveRequested = enabled
    workspace.media.meter.update(
      enabled: enabled, player: track?.player,
      at: ProcessInfo.processInfo.systemUptime)
  }

  private func pollPointer() {
    if lastDisplayID != workspace.displayID {
      updateDisplay()
    } else if lastDensity != workspace.density || lastOffset != workspace.horizontalOffset
      || lastDimensions != workspace.panelCustomization.dimensions
    {
      refreshPanelLayout()
    } else if lastBackdropStyle != workspace.background.style
      || lastSystemIsDark != workspace.background.systemIsDark
    {
      lastBackdropStyle = workspace.background.style
      lastSystemIsDark = workspace.background.systemIsDark
      applyFrame(
        expanded: workspace.expanded || pendingCollapse != nil || pendingDragCollapse != nil
          || workspace.dragProgress != nil)
    }
    pointerMoved()
  }

  private func revealFileTargets() {
    if workspace.tab != .shelf { workspace.select(.shelf, animated: false) }
    if !workspace.expanded { open(.passive) }
  }

  private func pointerMoved(isDragging: Bool = false) {
    guard let panel, let geometry else { return }
    let cursor = NSEvent.mouseLocation
    if !workspace.expanded || (isDragging && workspace.tab != .shelf) {
      let chip = panelFrames(on: geometry).compact
      let insideChip = chip.insetBy(dx: -2, dy: -3).intersection(geometry.screen).contains(cursor)
      if isDragging, insideChip, FileDrop.acceptsActiveDrag() {
        revealFileTargets()
        return
      }
      if !workspace.expanded {
        if workspace.dragProgress == nil,
          hover.shouldOpen(
            insideChip: insideChip,
            insideRearmArea: chip.insetBy(dx: -7, dy: -4).contains(cursor),
            hoverEnabled: workspace.trigger == .hover
          )
        {
          open(.passive)
        }
        return
      }
    }
    if hover.shouldClose(
      insidePanel: panel.frame.insetBy(dx: -8, dy: -10).contains(cursor),
      heldOpen: workspace.pinned || workspace.popoverOpen || FileDialog.isPresented
        || workspace.background.importing || workspace.dragProgress != nil
        || NSEvent.pressedMouseButtons != 0,
      at: ProcessInfo.processInfo.systemUptime
    ) {
      close(hoverInitiated: true)
    }
  }

  private func startMonitoringPointer() {
    let pointerEvents: NSEvent.EventTypeMask = [
      .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
    ]
    globalPointerEvents = NSEvent.addGlobalMonitorForEvents(matching: pointerEvents) {
      [weak self] event in
      let isDragging = event.type != .mouseMoved
      MainActor.assumeIsolated { self?.pointerMoved(isDragging: isDragging) }
    }
    localEvents = NSEvent.addLocalMonitorForEvents(matching: pointerEvents.union(.keyDown)) {
      [weak self] event in
      if event.type != .keyDown {
        let isDragging = event.type != .mouseMoved
        MainActor.assumeIsolated { self?.pointerMoved(isDragging: isDragging) }
        return event
      }
      let consumed = MainActor.assumeIsolated {
        guard let self else { return false }
        return self.handleKeyDown(event)
      }
      return consumed ? nil : event
    }
  }

  private func handleKeyDown(_ event: NSEvent) -> Bool {
    guard workspace.expanded, !workspace.popoverOpen, panel?.isKeyWindow == true else {
      return false
    }
    if event.keyCode == 53 {
      if workspace.tab == .media && workspace.mediaPresentation != .player {
        workspace.mediaPresentation = workspace.mediaPresentation.previous
        sendFeedback(.control)
      } else {
        close()
      }
      return true
    }
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    if flags == .command, let characters = event.charactersIgnoringModifiers {
      if characters == "," || characters == "7" {
        openSettings()
        return true
      }
      if let tab = WorkspaceTab.keyboardShortcuts[characters] {
        workspace.select(tab)
        sendFeedback(.selection)
        return true
      }
    }
    if flags.isEmpty, event.keyCode == 49, !(panel?.firstResponder is NSTextView),
      workspace.media.track != nil
    {
      if !event.isARepeat {
        workspace.media.togglePlayback()
        sendFeedback(.control)
      }
      return true
    }
    return false
  }

  private func updateDisplay() {
    guard let panel else { return }
    if workspace.floatingPlayerVisible { floatingPlayer?.fitToScreen() }
    let screens = NSScreen.screens
    workspace.screenChoices = screens.map { .init(id: Self.displayID($0), name: $0.localizedName) }
    let preferred = screens.first { $0.safeAreaInsets.top > 0 } ?? screens.first
    let screen = screens.first { Self.displayID($0) == workspace.displayID } ?? preferred
    lastDisplayID = workspace.displayID
    lastBackdropStyle = workspace.background.style
    lastSystemIsDark = workspace.background.systemIsDark
    guard let screen else {
      currentScreenID = nil
      geometry = nil
      panel.orderOut(nil)
      return
    }
    let dimensions = NotchGeometry(
      screen: screen.frame, left: screen.auxiliaryTopLeftArea,
      right: screen.auxiliaryTopRightArea, safeTop: screen.safeAreaInsets.top)
    geometry = dimensions
    currentScreenID = Self.displayID(screen)
    if let currentScreenID { _ = workspace.brightness.refresh(displayID: currentScreenID) }
    refreshPanelLayout()
    panel.orderFrontRegardless()
  }

  private func refreshPanelLayout() {
    lastDensity = workspace.density
    lastOffset = workspace.horizontalOffset
    lastDimensions = workspace.panelCustomization.dimensions
    guard let geometry else { return }
    layout.update(geometry, density: lastDensity, dimensions: lastDimensions)
    applyFrame(
      expanded: workspace.expanded || pendingCollapse != nil || pendingDragCollapse != nil
        || workspace.dragProgress != nil)
  }

  private func resizePresentation() {
    guard let panel, let geometry, workspace.expanded else { return }
    presentationResizeTask?.cancel()
    updateWave()
    guard !(workspace.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    else {
      applyFrame(expanded: true)
      return
    }

    let next = panelFrames(on: geometry).expanded
    let envelope = panel.frame.union(next)
    if panel.frame != envelope { panel.setFrame(envelope, display: false) }
    presentationResizeTask = Task { [weak self] in
      do {
        try await Task.sleep(for: .milliseconds(520))
      } catch {
        return
      }
      guard let self, workspace.expanded else { return }
      applyFrame(expanded: true)
    }
  }

  private func applyFrame(expanded: Bool, display: Bool = true) {
    guard let panel, let geometry else { return }
    let frames = panelFrames(on: geometry)
    let frame = expanded ? frames.expanded : frames.compact
    let wantsShadow = workspace.background.style != .black && expanded
    if panel.hasShadow != wantsShadow {
      panel.hasShadow = wantsShadow
    }
    if panel.frame != frame {
      panel.setFrame(frame, display: display)
    }
    if wantsShadow {
      panel.invalidateShadow()
    }
  }

  private func panelFrames(on geometry: NotchGeometry) -> (compact: CGRect, expanded: CGRect) {
    let frames = geometry.alignedFrames(
      compact: layout.compactSize(
        showsPower: workspace.compactPower != nil,
        showsBottomRow: workspace.hasCompactBottomRow),
      expanded: CGSize(width: layout.width, height: layout.height),
      offset: geometry.cutoutWidth == nil ? lastOffset : 0
    )
    let size = layout.expandedSize(for: workspace.tab, media: workspace.mediaPresentation)
    return (
      frames.compact,
      geometry.frame(
        width: size.width, height: size.height, offset: frames.expanded.midX - geometry.center)
    )
  }

  private func resizeCompactLyrics() {
    guard !workspace.expanded, workspace.dragProgress == nil, pendingCollapse == nil,
      pendingDragCollapse == nil, workspace.visibleCompactNotice == nil
    else { return }
    applyFrame(expanded: false)
  }

  private func updateAccessories() {
    if let currentScreenID, let level = workspace.brightness.refresh(displayID: currentScreenID),
      workspace.showsCompact(.brightness)
    {
      showCompactNotice(.brightness(level))
    }
    guard workspace.showLive, workspace.showEventCountdown,
      let reminder = workspace.agenda.upcomingCountdown(at: Date(), window: 300)
    else {
      lastReminderID = nil
      return
    }
    guard lastReminderID != reminder.event.id else { return }
    lastReminderID = reminder.event.id
    if workspace.expanded {
      workspace.announce(
        "\(reminder.event.title) · \(reminder.event.start.formatted(date: .omitted, time: .shortened))"
      )
    } else {
      showCompactNotice(.calendar(reminder))
    }
  }

  private func showCompactNotice(_ notice: NotchNotice) {
    guard !workspace.expanded, workspace.dragProgress == nil, pendingCollapse == nil,
      workspace.lowBatteryNotice == nil,
      workspace.compactNotice?.isCalendar != true || notice.isCalendar
    else { return }
    noticeTask?.cancel()
    if workspace.compactNotice == nil {
      workspace.compactNotice = notice
      applyFrame(expanded: false, display: false)
      workspace.compactNotice = nil
    }
    withAnimation(openMotion) { workspace.compactNotice = notice }
    noticeTask = Task { [weak self] in
      do { try await Task.sleep(for: notice.duration) } catch { return }
      guard let self, workspace.compactNotice == notice else { return }
      withAnimation(closeMotion, completionCriteria: .removed) {
        workspace.compactNotice = nil
      } completion: { [weak self] in
        guard let self, workspace.compactNotice == nil, !workspace.expanded,
          workspace.dragProgress == nil, pendingCollapse == nil
        else { return }
        applyFrame(expanded: false)
      }
    }
  }

  private func showLowBatteryAlert(_ level: LowBatteryLevel) {
    lowBatteryTask?.cancel()
    if !workspace.expanded, workspace.dragProgress == nil, pendingCollapse == nil,
      workspace.visibleCompactNotice == nil
    {
      workspace.lowBatteryAlert = level
      applyFrame(expanded: false, display: false)
      workspace.lowBatteryAlert = nil
    }
    withAnimation(openMotion) { workspace.lowBatteryAlert = level }
    sendFeedback(.boundary)
    let duration = workspace.lowBatteryNotice?.duration ?? .seconds(5)
    lowBatteryTask = Task { [weak self] in
      do { try await Task.sleep(for: duration) } catch { return }
      self?.dismissLowBatteryAlert()
    }
  }

  private func dismissLowBatteryAlert() {
    lowBatteryTask?.cancel()
    guard workspace.lowBatteryAlert != nil else { return }
    withAnimation(closeMotion, completionCriteria: .removed) {
      workspace.lowBatteryAlert = nil
    } completion: { [weak self] in
      guard let self, workspace.visibleCompactNotice == nil, !workspace.expanded,
        workspace.dragProgress == nil, pendingCollapse == nil
      else { return }
      applyFrame(expanded: false)
    }
  }

  private func handlePowerChange(status: BatteryStatus?, transition: PowerTransition?) {
    if status?.pluggedIn != false { dismissLowBatteryAlert() }
    workspace.battery = status
    if let level = lowBatteryAlerts.update(status) { showLowBatteryAlert(level) }
    guard let transition, let status, workspace.showLive else { return }
    powerHUDTask?.cancel()
    pendingPowerCollapse = nil
    sendFeedback(transition == .connected ? .success : .close)
    let hud = PowerHUDState(
      connected: transition == .connected,
      percent: status.percent,
      timeRemainingMinutes: status.timeRemainingMinutes)
    if workspace.showsCompact(.power), !workspace.expanded, pendingOpen == nil,
      workspace.dragProgress == nil
    {
      workspace.powerHUD = hud
      applyFrame(expanded: false, display: false)
      workspace.powerHUD = nil
      withAnimation(openMotion) {
        workspace.powerHUD = hud
      }
    } else {
      withAnimation(openMotion) {
        workspace.powerHUD = hud
      }
    }
    powerHUDTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(3.0))
      guard !Task.isCancelled, let self else { return }
      let collapseID = UUID()
      self.pendingPowerCollapse = collapseID
      withAnimation(self.closeMotion, completionCriteria: .removed) {
        self.workspace.powerHUD = nil
      } completion: { [weak self] in
        guard let self, self.pendingPowerCollapse == collapseID, self.workspace.powerHUD == nil,
          !self.workspace.expanded, self.pendingOpen == nil, self.workspace.dragProgress == nil
        else { return }
        self.applyFrame(expanded: false)
        self.pendingPowerCollapse = nil
      }
    }
  }

  private static func displayID(_ screen: NSScreen) -> Int {
    screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? Int ?? 0
  }

  private func repeating(_ interval: Double, action: @MainActor @escaping () -> Void) -> Timer {
    let timer = Timer(timeInterval: interval, repeats: true) { _ in
      MainActor.assumeIsolated { action() }
    }
    timer.tolerance = interval * 0.12
    RunLoop.main.add(timer, forMode: .common)
    return timer
  }

  private func registerShortcut() {
    var event = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let context = Unmanaged.passUnretained(self).toOpaque()
    let result = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, pointer in
        guard let pointer else { return OSStatus(eventNotHandledErr) }
        MainActor.assumeIsolated {
          Unmanaged<OverlayController>.fromOpaque(pointer).takeUnretainedValue().toggle()
        }
        return noErr
      }, 1, &event, context, &eventHandler)
    if result == noErr {
      let key = EventHotKeyID(signature: 0x4152_434C, id: 1)
      let status = RegisterEventHotKey(
        UInt32(kVK_Space), UInt32(optionKey | shiftKey),
        key, GetApplicationEventTarget(), 0, &hotKey)
      workspace.keyboardAvailable = status == noErr
    } else {
      workspace.keyboardAvailable = false
    }
  }
}
