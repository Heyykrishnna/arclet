import AppKit

@main
@MainActor
struct ArcletApp {
  static func main() {
    if CommandLine.arguments.dropFirst().first == ClaudeUsageBridge.argument {
      ClaudeUsageBridge.runFromStandardInput()
      return
    }
    let app = NSApplication.shared
    let delegate = ArcletDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.mainMenu = mainMenu(delegate: delegate)
    withExtendedLifetime(delegate) { app.run() }
  }

  private static func mainMenu(delegate: ArcletDelegate) -> NSMenu {
    let main = NSMenu()
    let appMenu = NSMenu(title: "Arclet")
    let appItem = NSMenuItem()
    appItem.submenu = appMenu
    main.addItem(appItem)
    let settings = appMenu.addItem(
      withTitle: "Settings…", action: #selector(ArcletDelegate.openSettings), keyEquivalent: ",")
    settings.target = delegate
    appMenu.addItem(
      withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    appMenu.addItem(.separator())
    let quitItem = appMenu.addItem(
      withTitle: "Quit Arclet", action: #selector(ArcletDelegate.quit), keyEquivalent: "q")
    quitItem.target = delegate
    let edit = NSMenu(title: "Edit")
    let item = NSMenuItem()
    item.submenu = edit
    main.addItem(item)
    edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
    redo.keyEquivalentModifierMask = [.command, .shift]
    edit.addItem(.separator())
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(
      withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    return main
  }
}

@MainActor
final class ArcletDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
  private var instanceLock: NotchInstanceLock?
  private var openOnStart = false
  private var overlay: OverlayController?
  private var statusItem: NSStatusItem?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let identifier = Bundle.main.bundleIdentifier ?? "local.arclet.workspace"
    let lockURL = FileManager.default.temporaryDirectory.appendingPathComponent(
      identifier + ".notch.lock")
    openOnStart = openOnStart || ProcessInfo.processInfo.arguments.contains("--open")

    let build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 18
    let previousCopies = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
      .filter {
        guard $0.processIdentifier != ProcessInfo.processInfo.processIdentifier,
          !$0.isTerminated,
          let url = $0.bundleURL,
          let version = Bundle(url: url)?.infoDictionary?["CFBundleVersion"] as? String,
          let previousBuild = Int(version)
        else { return false }
        return previousBuild < build
      }
    guard !previousCopies.isEmpty else {
      startOverlay(lockURL: lockURL)
      return
    }
    for copy in previousCopies { _ = copy.terminate() }
    Task { [weak self] in
      let deadline = ContinuousClock.now.advanced(by: .seconds(2))
      while previousCopies.contains(where: { !$0.isTerminated }), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(40))
      }
      guard let self else { return }
      if previousCopies.allSatisfy(\.isTerminated) {
        self.startOverlay(lockURL: lockURL)
      } else {
        let alert = NSAlert()
        alert.messageText = "Another copy of Arclet is still open"
        alert.informativeText = "Quit that copy from the menu bar, then open this version again."
        alert.runModal()
        NSApp.terminate(nil)
      }
    }
  }

  private func startOverlay(lockURL: URL) {
    guard let lock = NotchInstanceLock(url: lockURL) else {
      NSApp.terminate(nil)
      return
    }
    instanceLock = lock
    let controller = OverlayController(workspace: Workspace())
    overlay = controller
    controller.start()
    setUpMenu()
    if openOnStart {
      controller.open(.command)
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if let overlay { overlay.open(.command) } else { openOnStart = true }
    return true
  }

  func applicationWillTerminate(_ notification: Notification) { overlay?.stop() }

  @objc private func openArclet() { overlay?.open(.command) }
  @objc private func toggleFloatingPlayer() { overlay?.toggleFloatingPlayer() }
  @objc func openSettings() { overlay?.openSettings() }
  @objc func quit() { NSApp.terminate(nil) }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem.action == #selector(toggleFloatingPlayer) {
      menuItem.state = overlay?.floatingPlayerVisible == true ? .on : .off
    }
    return true
  }

  private func setUpMenu() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let image = NSImage(
      systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Arclet")
    image?.isTemplate = true
    item.button?.image = image
    item.button?.setAccessibilityLabel("Arclet menu")
    let menu = NSMenu()
    let actions: [(String, Selector, String)] = [
      ("Open Arclet", #selector(openArclet), ""),
      ("Floating Player", #selector(toggleFloatingPlayer), ""),
      ("Settings…", #selector(openSettings), ","),
      ("Quit Arclet", #selector(quit), "q"),
    ]
    for (title, action, key) in actions {
      let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
      entry.target = self
      menu.addItem(entry)
    }
    item.menu = menu
    statusItem = item
  }
}
