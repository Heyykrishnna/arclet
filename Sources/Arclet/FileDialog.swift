import AppKit

@MainActor
enum FileDialog {
  private static var active: NSSavePanel?

  static var isPresented: Bool { active != nil }

  static func show(
    _ panel: NSSavePanel, completion: @escaping (NSApplication.ModalResponse) -> Void
  ) {
    guard active == nil else { return }
    active = panel
    NSApp.activate()
    panel.begin { response in
      active = nil
      completion(response)
    }
  }
}
