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

