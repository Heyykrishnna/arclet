import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
  init(
    workspace: Workspace, layout: PanelLayout,
    feedback: @escaping @MainActor @Sendable (NotchFeedback) -> Void,
    openFeature: @escaping (WorkspaceTab, ToolPage?) -> Void,
    quit: @escaping @MainActor @Sendable () -> Void = { NSApp.terminate(nil) }
  ) {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 840, height: 640),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered, defer: false)
    window.title = "Arclet Settings"
    window.isReleasedWhenClosed = false
    window.tabbingMode = .disallowed
    window.contentMinSize = NSSize(width: 690, height: 460)
    window.contentView = NSHostingView(
      rootView: SettingsPage(
        workspace: workspace, layout: layout, openFeature: openFeature, quit: quit
      )
      .environment(\.notchFeedback, feedback))
    window.center()
    super.init(window: window)
    shouldCascadeWindows = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("Settings are created programmatically.") }

  func present() {
    guard let window else { return }
    NSApp.activate()
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
  }
}
