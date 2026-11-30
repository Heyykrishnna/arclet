import AppKit

@main
@MainActor
struct ArcletApp {
  static func main() {
    let app = NSApplication.shared
    let delegate = ArcletDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.mainMenu = editingMenu()
    withExtendedLifetime(delegate) { app.run() }
  }

  private static func editingMenu() -> NSMenu {
    let main = NSMenu()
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

