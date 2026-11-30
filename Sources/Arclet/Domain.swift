import Foundation

enum WorkspaceTab: String, CaseIterable, Identifiable {
  case home = "Home"
  case media = "Media"
  case calendar = "Agenda"
  case focus = "Focus"
  case shelf = "Shelf"
  case tools = "Tools"
  case settings = "Settings"

  var id: Self { self }

  var icon: String {
    switch self {
    case .home: "square.grid.2x2"
    case .media: "waveform"
    case .calendar: "calendar"
    case .focus: "timer"
    case .shelf: "tray"
    case .tools: "sparkle"
    case .settings: "gearshape"
    }
  }
}

enum Accent: String, CaseIterable, Identifiable {
  case silver = "Silver"
  case pearl = "Pearl"
  case frost = "Frost"
  case slate = "Slate"

  var id: Self { self }
}

enum PanelDensity: String, CaseIterable, Identifiable {
  case standard = "Standard"
  case spacious = "Spacious"

  var id: Self { self }
  var width: CGFloat { self == .standard ? 740 : 852 }
  var height: CGFloat { self == .standard ? 310 : 345 }
}

enum Trigger: String, CaseIterable, Identifiable {
  case hover = "Hover or click"
  case click = "Click only"

  var id: Self { self }
}

enum Surface: String, CaseIterable, Identifiable {
  case smoked = "Smoked"
  case frosted = "Frosted"

  var id: Self { self }
}

enum ToolPage: String, CaseIterable, Identifiable {
  case notes = "Notes"
  case prompter = "Prompter"
  case mirror = "Mirror"
  case clipboard = "Clipboard"
  case shortcuts = "Shortcuts"

  var id: Self { self }

  var icon: String {
    switch self {
    case .notes: "note.text"
    case .prompter: "text.alignleft"
    case .mirror: "video"
    case .clipboard: "list.clipboard"
    case .shortcuts: "command"
    }
  }
}

