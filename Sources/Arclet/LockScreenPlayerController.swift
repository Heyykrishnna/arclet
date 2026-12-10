import AppKit
import OSLog
import SwiftUI

struct LockScreenPlayerLayout: Equatable {
  let frame: CGRect
  let showsLyrics: Bool

  init?(screen: CGRect, wantsLyrics: Bool) {
    let width = min(366, (screen.width * 0.34 - 24).rounded(.down))
    let bottom = (screen.minY + screen.height * 0.28).rounded(.up)
    let top = (screen.maxY - screen.height * 0.29).rounded(.down)
    let availableHeight = top - bottom
    guard width >= 244, availableHeight >= 142 else { return nil }
    showsLyrics = wantsLyrics && availableHeight >= 262
    let height = showsLyrics ? min(322, availableHeight) : 142
    frame = CGRect(
      x: screen.maxX - 24 - width, y: bottom + (availableHeight - height) / 2,
      width: width, height: height
    )
  }
}

final class LockScreenPlayerPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  init(frame: CGRect) {
    super.init(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    canBecomeVisibleWithoutLogin = true
    isReleasedWhenClosed = false
    isOpaque = false
    isFloatingPanel = true
    isMovable = false
    hidesOnDeactivate = false
    animationBehavior = .none
    backgroundColor = .clear
    appearance = NSAppearance(named: .darkAqua)
    collectionBehavior = [.stationary, .ignoresCycle]
    sharingType = .none
    setAccessibilityLabel("Arclet Lock Screen player")
  }
}

private final class LockScreenHostingView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class LockScreenPlayerController {
  private enum Signal: Sendable {
    case lock, unlock, wake, sleep, session
  }

  private let workspace: Workspace
  private let logger = Logger(subsystem: "local.arclet.workspace", category: "LockScreenPlayer")
  private var panel: LockScreenPlayerPanel?
  private var space: LockScreenSpace?
  private var layout: LockScreenPlayerLayout?
  private var retryTask: Task<Void, Never>?
  private var workspaceObservers: [NSObjectProtocol] = []
  private var lockObservers: [NSObjectProtocol] = []
  private var displaySleeping = false
  private var sessionWasLocked = false
  private var retryCount = 0

  var isVisible: Bool { panel != nil }
  var needsPlaybackUpdates: Bool { sessionWasLocked && !displaySleeping }

  init(workspace: Workspace) { self.workspace = workspace }

  func start() {
    let distributed = DistributedNotificationCenter.default()
    lockObservers = [
      observe(.init("com.apple.screenIsLocked"), signal: .lock, in: distributed),
      observe(.init("com.apple.screenIsUnlocked"), signal: .unlock, in: distributed),
    ]
    let center = NSWorkspace.shared.notificationCenter
    workspaceObservers = [
      observe(NSWorkspace.screensDidSleepNotification, signal: .sleep, in: center),
      observe(NSWorkspace.screensDidWakeNotification, signal: .wake, in: center),
      observe(NSWorkspace.sessionDidResignActiveNotification, signal: .session, in: center),
      observe(NSWorkspace.sessionDidBecomeActiveNotification, signal: .session, in: center),
    ]
    refresh()
  }

  func stop() {
    let distributed = DistributedNotificationCenter.default()
    lockObservers.forEach(distributed.removeObserver)
    workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    lockObservers.removeAll()
    workspaceObservers.removeAll()
    retryTask?.cancel()
    hide()
    sessionWasLocked = false
  }

  func refresh(forcePlacement: Bool = false) {
    guard workspace.showLockScreenPlayer, LockScreenSpace.isSupported,
      LockScreenSpace.isCurrentSessionLocked
    else {
      if sessionWasLocked { hide() }
      sessionWasLocked = false
      retryCount = 0
      return
    }

    if !sessionWasLocked {
      sessionWasLocked = true
      workspace.lockScreenPlayerMessage = nil
      workspace.media.refresh()
    }
    guard !displaySleeping,
      workspace.media.track?.player.isPrimaryMusicPlayer == true,
      let screen = NSScreen.screens.first,
      let nextLayout = LockScreenPlayerLayout(
        screen: screen.frame, wantsLyrics: workspace.showLockScreenLyrics)
    else {
      hide()
      return
    }
    guard retryCount < 4 else { return }

    if let panel, let space, layout == nextLayout {
      if forcePlacement && !space.present(windowNumber: panel.windowNumber) { placementFailed() }
      return
    }
    hide()
    guard let space = LockScreenSpace() else {
      placementFailed()
      return
    }
    self.space = space
    let panel = LockScreenPlayerPanel(frame: nextLayout.frame)
    let hosting = LockScreenHostingView(
      rootView: LockScreenPlayerView(workspace: workspace, showsLyrics: nextLayout.showsLyrics) {
        [weak self] in
        guard let self, isVisible, workspace.showLockScreenPlayer, !displaySleeping else {
          return false
        }
        return LockScreenSpace.isCurrentSessionLocked
      })
    hosting.sizingOptions = []
    panel.contentView = hosting
    panel.setFrame(nextLayout.frame, display: false)
    panel.alphaValue = 0
    panel.orderFrontRegardless()
    self.panel = panel
    guard space.present(windowNumber: panel.windowNumber) else {
      placementFailed()
      return
    }
    layout = nextLayout
    retryCount = 0
    workspace.lockScreenPlayerMessage = nil
    logger.info("Presented the Arclet Lock Screen player.")
    if workspace.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      panel.alphaValue = 1
    } else {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.22
        panel.animator().alphaValue = 1
      }
    }
  }

  private func hide() {
    panel?.orderOut(nil)
    panel?.close()
    panel = nil
    space?.invalidate()
    space = nil
    layout = nil
  }

  private func placementFailed() {
    hide()
    retryCount += 1
    if retryCount >= 4 {
      workspace.lockScreenPlayerMessage = "Arclet couldn’t show the player on this Lock Screen."
      logger.error("WindowServer did not accept the Lock Screen player.")
    }
  }

  private func observe(_ name: Notification.Name, signal: Signal, in center: NotificationCenter)
    -> NSObjectProtocol
  {
    center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
      Task { @MainActor in self?.handle(signal) }
    }
  }

  private func handle(_ signal: Signal) {
    switch signal {
    case .sleep:
      displaySleeping = true
      retryTask?.cancel()
      hide()
    case .unlock:
      hide()
      retryTask?.cancel()
    case .wake, .lock, .session:
      if signal == .wake { displaySleeping = false }
      guard workspace.showLockScreenPlayer else { return }
      retryTask?.cancel()
      refresh(forcePlacement: true)
      retryTask = Task { [weak self] in
        for delay in [180, 420, 850] {
          do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
          self?.refresh(forcePlacement: true)
        }
      }
    }
  }
}
