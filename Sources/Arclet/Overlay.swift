import AppKit
import Carbon.HIToolbox
import EventKit
import Observation
import SwiftUI

@MainActor
@Observable
final class PanelLayout {
  var width: CGFloat = PanelDensity.standard.width
  var height: CGFloat = PanelDensity.standard.height
  var compactWidth: CGFloat = 150
  var cutoutWidth: CGFloat = 80
  var compactHeight: CGFloat = 30
  var contentInset: CGFloat = 29
  var hardware = false

  func update(_ geometry: NotchGeometry, density: PanelDensity) {
    let width = min(density.width, geometry.screen.width - 12)
    let height = min(density.height, geometry.screen.height - geometry.topInset)
    let compactWidth = min((geometry.cutoutWidth ?? 74) + 82, width)
    let cutoutWidth = geometry.cutoutWidth ?? 52
    let compactHeight = geometry.compactHeight
    let contentInset = geometry.cutoutWidth == nil ? 12 : geometry.compactHeight + 3
    if self.width != width { self.width = width }
    if self.height != height { self.height = height }
    if self.compactWidth != compactWidth { self.compactWidth = compactWidth }
    if self.cutoutWidth != cutoutWidth { self.cutoutWidth = cutoutWidth }
    if self.compactHeight != compactHeight { self.compactHeight = compactHeight }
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
  private var displayObservers: [NSObjectProtocol] = []
  private var waveRequested = false
  private var lastDisplayID = 0
  private var lastOffset = 0.0
  private var lastDensity: PanelDensity = .standard

  init(workspace: Workspace) {
    self.workspace = workspace
    let hosting = NSHostingView(
      rootView: OverlayView(
        workspace: workspace, layout: layout,
        chipAction: { [weak self] in self?.open(pinned: true, focus: true) },
        close: { [weak self] in self?.close() },
        pin: { [weak self] in self?.togglePin() },
        feedback: { [weak self] in self?.sendFeedback($0) },
        revealFileTargets: { [weak self] in self?.revealFileTargets() },
        requestKeyboard: { [weak self] in self?.requestKeyboard() }
      ))
    hosting.sizingOptions = []
    panel = NotchPanel(view: hosting)
  }

  func start() {
    updateDisplay()
    workspace.refresh()
    workspace.audio.start()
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
      workspace.tick()
      updateWave()
    }
    refreshTimer = repeating(3) { [weak self] in
      guard let self else { return }
      if pendingOpen == nil, pendingCollapse == nil,
        workspace.expanded || workspace.showLive && workspace.media.hasConnection
      {
        workspace.media.refresh()
      }
      if workspace.expanded, pendingOpen == nil { workspace.battery = BatteryStatus.current() }
    }
  }

  func stop() {
    cursorTimer?.invalidate()
    appTimer?.invalidate()
    refreshTimer?.invalidate()
    pendingOpen = nil
    displayObservers.forEach(NotificationCenter.default.removeObserver)
    if let localEvents { NSEvent.removeMonitor(localEvents) }
    if let globalPointerEvents { NSEvent.removeMonitor(globalPointerEvents) }
    if let hotKey { UnregisterEventHotKey(hotKey) }
    if let eventHandler { RemoveEventHandler(eventHandler) }
    workspace.audio.stop()
    workspace.media.meter.update(
      enabled: false, player: nil, at: ProcessInfo.processInfo.systemUptime)
    workspace.stopCapture()
    panel?.orderOut(nil)
  }

  func toggle() {
    if workspace.expanded { close() } else { open(pinned: true, focus: true) }
  }

  func openSettings() {
    workspace.select(.settings)
    open(pinned: true, focus: true)
  }

  func open(pinned: Bool, focus: Bool = false) {
    guard let panel, geometry != nil else { return }
    pendingCollapse = nil
    workspace.pinned = pinned
    if !workspace.expanded {
      let transition = UUID()
      pendingOpen = transition
      workspace.date = Date()
      applyFrame(expanded: true, display: false)
      withAnimation(motion, completionCriteria: .removed) {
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
    }
    if focus || !panel.isVisible { panel.orderFrontRegardless() }
    if focus { panel.makeKey() }
    hover.resetExit()
  }

