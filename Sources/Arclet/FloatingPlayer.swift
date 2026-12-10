import AppKit
import SwiftUI

enum FloatingPlayerLayout {
  enum Presentation {
    case idle, compact, lyrics

    init(showsLyrics: Bool, hasTrack: Bool) {
      self = showsLyrics ? .lyrics : hasTrack ? .compact : .idle
    }

    var height: CGFloat {
      switch self {
      case .idle: 64
      case .compact: 142
      case .lyrics: 386
      }
    }
  }

  static let transitionDuration = 0.24

  static func frame(
    in visible: CGRect, from current: CGRect?, presentation: Presentation
  ) -> CGRect {
    let margin = min(14, max(0, (min(visible.width, visible.height) - 1) / 2))
    let available = visible.insetBy(dx: margin, dy: margin)
    let width = min(348, available.width)
    let height = min(presentation.height, available.height)
    let left = current?.minX ?? available.maxX - width
    let top = current?.maxY ?? available.maxY
    return CGRect(
      x: max(available.minX, min(left, available.maxX - width)),
      y: max(available.minY, min(top - height, available.maxY - height)),
      width: width, height: height)
  }
}

private final class FloatingPlayerPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}

@MainActor
final class FloatingPlayerController {
  private let workspace: Workspace
  private let panel: NSPanel
  private var positioned = false

  init(workspace: Workspace) {
    self.workspace = workspace
    panel = FloatingPlayerPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    panel.title = "Arclet Floating Player"
    panel.isReleasedWhenClosed = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.appearance = NSAppearance(named: .darkAqua)
    panel.level = .floating
    panel.isFloatingPanel = true
    panel.becomesKeyOnlyIfNeeded = false
    panel.hidesOnDeactivate = false
    panel.isMovableByWindowBackground = true
    panel.animationBehavior = .none
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.setAccessibilityLabel("Arclet Floating Player")
  }

  func show() {
    guard !panel.isVisible else { return }
    let hosting = NSHostingView(
      rootView: FloatingPlayerView(workspace: workspace) { [weak self] presentation in
        self?.fitToScreen(presentation: presentation, animated: true)
      })
    hosting.sizingOptions = []
    panel.contentView = hosting
    fitToScreen()
    panel.orderFrontRegardless()
  }

  func hide() {
    panel.orderOut(nil)
    panel.contentView = nil
  }

  func fitToScreen() { fitToScreen(presentation: workspace.floatingPlayerPresentation) }

