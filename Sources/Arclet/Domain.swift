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

struct TaskItem: Codable, Identifiable, Equatable {
  var id = UUID()
  var title: String
  var done = false
}

struct ShelfItem: Codable, Identifiable, Equatable {
  var id = UUID()
  let path: String
  let bookmark: Data?

  init(url: URL) {
    path = url.standardizedFileURL.path
    bookmark = try? url.bookmarkData(includingResourceValuesForKeys: nil, relativeTo: nil)
  }

  var url: URL {
    if let bookmark {
      var stale = false
      if let resolved = try? URL(
        resolvingBookmarkData: bookmark,
        options: [.withoutUI, .withoutMounting],
        relativeTo: nil,
        bookmarkDataIsStale: &stale
      ) {
        return resolved
      }
    }
    return URL(fileURLWithPath: path)
  }
}

enum TimerMode: String, Codable, CaseIterable, Identifiable {
  case focus = "Focus"
  case shortBreak = "Break"
  case longBreak = "Long break"

  var id: Self { self }

  var defaults: Int {
    switch self {
    case .focus: 25
    case .shortBreak: 5
    case .longBreak: 15
    }
  }
}

struct TimerState: Codable, Equatable {
  static let adjustmentRange = 1...(180 * 60)

  var mode: TimerMode = .focus
  private(set) var total = 25 * 60
  private(set) var remaining = 25 * 60
  private(set) var deadline: Date?

  func seconds(at date: Date) -> Int {
    guard let deadline else { return remaining }
    return max(0, Int(ceil(deadline.timeIntervalSince(date))))
  }

  mutating func reset(mode: TimerMode, minutes: Int) {
    self.mode = mode
    total = min(180, max(1, minutes)) * 60
    remaining = total
    deadline = nil
  }

  mutating func start(at date: Date) {
    guard deadline == nil else { return }
    if remaining == 0 { remaining = total }
    deadline = date.addingTimeInterval(Double(remaining))
  }

  mutating func adjust(remaining seconds: Int, at date: Date) {
    let adjusted = min(
      Self.adjustmentRange.upperBound, max(Self.adjustmentRange.lowerBound, seconds))
    total = max(total, adjusted)
    remaining = adjusted
    if deadline != nil { deadline = date.addingTimeInterval(Double(adjusted)) }
  }

  mutating func pause(at date: Date) {
    remaining = seconds(at: date)
    deadline = nil
  }

  @discardableResult
  mutating func finishIfNeeded(at date: Date) -> Bool {
    guard deadline != nil, seconds(at: date) == 0 else { return false }
    pause(at: date)
    return true
  }
}

struct NotchGeometry {
  let screen: CGRect
  let left: CGRect?
  let right: CGRect?
  let safeTop: CGFloat

  var cutoutWidth: CGFloat? {
    guard safeTop > 0, let left, let right, right.minX > left.maxX else { return nil }
    return right.minX - left.maxX
  }

  var center: CGFloat {
    guard cutoutWidth != nil, let left, let right else { return screen.midX }
    return (left.maxX + right.minX) / 2
  }

  var topInset: CGFloat { cutoutWidth == nil ? 6 : 0 }
  var compactHeight: CGFloat { cutoutWidth == nil ? 30 : max(safeTop, 28) }

  func alignedFrames(compact: CGSize, expanded: CGSize, offset: CGFloat) -> (
    compact: CGRect, expanded: CGRect
  ) {
    let expandedFrame = frame(width: expanded.width, height: expanded.height, offset: offset)
    let compactFrame = frame(
      width: compact.width, height: compact.height, offset: expandedFrame.midX - center
    )
    return (compactFrame, expandedFrame)
  }

  func frame(width: CGFloat, height: CGFloat, offset: CGFloat = 0) -> CGRect {
    let width = min(max(width, 1), screen.width)
    let height = min(max(height, 1), max(1, screen.height - topInset))
    let proposedOrigin = center + offset - width / 2
    let x = max(screen.minX, min(proposedOrigin, screen.maxX - width))
    return CGRect(x: x, y: screen.maxY - topInset - height, width: width, height: height)
  }
}

struct LyricLine: Identifiable, Equatable, Sendable {
  let id: Int
  let time: Double
  let text: String
}

enum Lyrics {
  static func activeIndex(in lines: [LyricLine], at time: Double) -> Int? {
    lines.lastIndex { $0.time <= time }
  }

  static func parse(_ source: String) -> [LyricLine] {
    let pattern = /\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]/
    let offsetPattern = /\[offset:([+-]?\d+)\]/
    let offset =
      source.firstMatch(of: offsetPattern)
      .flatMap { Double($0.1) }.map { $0 / 1_000 } ?? 0
    var lines: [LyricLine] = []

    for row in source.split(whereSeparator: \.isNewline) {
      let matches = row.matches(of: pattern)
      guard let last = matches.last else { continue }
      let content = row[last.range.upperBound...].trimmingCharacters(in: .whitespaces)
      guard !content.isEmpty else { continue }
      for match in matches {
        guard let minutes = Double(match.1), let seconds = Double(match.2), seconds < 60 else {
          continue
        }
        let fraction = match.3.flatMap { Double("0.\($0)") } ?? 0
        let time = max(0, minutes * 60 + seconds + fraction + offset)
        lines.append(LyricLine(id: lines.count, time: time, text: content))
      }
    }

    return lines.sorted {
      $0.time == $1.time ? $0.id < $1.id : $0.time < $1.time
    }
  }
}

enum MeetingLink {
  private static let hosts = [
    "meet.google.com", "zoom.us", "zoom.com", "teams.microsoft.com",
    "teams.live.com", "webex.com", "whereby.com",
  ]

  static func find(in strings: [String?]) -> URL? {
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    for string in strings.compactMap({ $0 }) {
      let range = NSRange(string.startIndex..<string.endIndex, in: string)
      let matches = detector?.matches(in: string, range: range) ?? []
      for candidate in matches.compactMap(\.url) {
        guard candidate.scheme?.lowercased() == "https", let host = candidate.host?.lowercased()
        else { continue }
        if hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return candidate }
      }
    }
    return nil
  }
}

enum PrompterText {
  static func lines(_ text: String) -> [String] {
    text.split(whereSeparator: \.isNewline).flatMap { paragraph in
      var result: [String] = []
      var line = ""
      for word in paragraph.split(whereSeparator: \.isWhitespace) {
        if !line.isEmpty, line.count + word.count > 68 {
          result.append(line)
          line = ""
        }
        line += line.isEmpty ? String(word) : " " + word
      }
      if !line.isEmpty { result.append(line) }
      return result
    }
  }

  static func words(_ text: String) -> [String] {
    text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
  }
}

