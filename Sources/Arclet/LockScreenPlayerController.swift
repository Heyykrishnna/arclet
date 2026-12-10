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

