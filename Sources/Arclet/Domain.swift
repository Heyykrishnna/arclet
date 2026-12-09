import Foundation

enum WorkspaceTab: String, CaseIterable, Codable, Identifiable {
  case home = "Home"
  case media = "Media"
  case calendar = "Agenda"
  case focus = "Focus"
  case shelf = "Shelf"
  case tools = "Tools"
  case agents = "Agents"

  var id: Self { self }

  static let keyboardShortcuts: [String: Self] = [
    "1": .home, "2": .media, "3": .calendar, "4": .focus,
    "5": .shelf, "6": .tools, "8": .agents,
  ]

  var icon: String {
    switch self {
    case .home: "square.grid.2x2"
    case .media: "waveform"
    case .calendar: "calendar"
    case .focus: "timer"
    case .shelf: "tray"
    case .tools: "sparkle"
    case .agents: "cpu"
    }
  }
}

enum Accent: String, CaseIterable, Identifiable {
  case silver = "Silver"
  case pearl = "Pearl"
  case frost = "Frost"
  case slate = "Slate"
  case amber = "Amber"
  case sage = "Sage"

  var id: Self { self }
}

enum PanelDensity: String, CaseIterable, Identifiable {
  case standard = "Standard"
  case spacious = "Spacious"

  var id: Self { self }
  var label: String { self == .standard ? "Compact" : rawValue }
  var width: CGFloat { self == .standard ? 740 : 852 }
  var height: CGFloat { self == .standard ? 326 : 386 }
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
  case colors = "Colors"
  case shortcuts = "Shortcuts"
  case controls = "Controls"

  var id: Self { self }

  var icon: String {
    switch self {
    case .notes: "note.text"
    case .prompter: "text.alignleft"
    case .mirror: "video"
    case .clipboard: "list.clipboard"
    case .colors: "eyedropper"
    case .shortcuts: "command"
    case .controls: "slider.horizontal.3"
    }
  }
}

struct PickedColor: Codable, Identifiable, Equatable {
  var id = UUID()
  let red: Double
  let green: Double
  let blue: Double
  var date = Date()

  var hex: String {
    String(
      format: "#%02X%02X%02X",
      Int((min(1, max(0, red)) * 255).rounded()),
      Int((min(1, max(0, green)) * 255).rounded()),
      Int((min(1, max(0, blue)) * 255).rounded()))
  }

  var rgbString: String {
    let r = Int((min(1, max(0, red)) * 255).rounded())
    let g = Int((min(1, max(0, green)) * 255).rounded())
    let b = Int((min(1, max(0, blue)) * 255).rounded())
    return "rgb(\(r), \(g), \(b))"
  }

  var hslString: String {
    let r = min(1, max(0, red))
    let g = min(1, max(0, green))
    let b = min(1, max(0, blue))
    let maximum = max(r, g, b)
    let minimum = min(r, g, b)
    let lightness = (maximum + minimum) / 2
    let delta = maximum - minimum
    guard delta > 0.0001 else {
      return "hsl(0, 0%, \(Int((lightness * 100).rounded()))%)"
    }
    let saturation =
      lightness > 0.5 ? delta / (2 - maximum - minimum) : delta / (maximum + minimum)
    var hue: Double
    if maximum == r {
      hue = (g - b) / delta + (g < b ? 6 : 0)
    } else if maximum == g {
      hue = (b - r) / delta + 2
    } else {
      hue = (r - g) / delta + 4
    }
    hue *= 60
    return
      "hsl(\(Int(hue.rounded())), \(Int((saturation * 100).rounded()))%, \(Int((lightness * 100).rounded()))%)"
  }

  var swiftUILiteral: String {
    String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", red, green, blue)
  }
}

struct StopwatchState: Codable, Equatable {
  private(set) var accumulated: TimeInterval = 0
  private(set) var startedAt: Date?
  private(set) var laps: [TimeInterval] = []

  var running: Bool { startedAt != nil }

  func elapsed(at date: Date) -> TimeInterval {
    guard let startedAt else { return accumulated }
    return max(0, accumulated + date.timeIntervalSince(startedAt))
  }

  mutating func start(at date: Date) {
    guard startedAt == nil else { return }
    startedAt = date
  }

  mutating func pause(at date: Date) {
    accumulated = elapsed(at: date)
    startedAt = nil
  }

  mutating func toggle(at date: Date) {
    if running { pause(at: date) } else { start(at: date) }
  }

  mutating func recordLap(at date: Date) {
    let current = elapsed(at: date)
    guard current > 0 else { return }
    laps.insert(current, at: 0)
    if laps.count > 24 { laps.removeLast() }
  }

  mutating func reset() {
    accumulated = 0
    startedAt = nil
    laps.removeAll()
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
  mutating func finishIfNeeded(at date: Date, automaticBreakMinutes: Int? = nil) -> Bool {
    guard deadline != nil, seconds(at: date) == 0 else { return false }
    if mode == .focus, let automaticBreakMinutes {
      reset(mode: .shortBreak, minutes: automaticBreakMinutes)
      start(at: date)
    } else {
      pause(at: date)
    }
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
  var segments: [LyricSegment] = []
}

struct LyricSegment: Hashable, Sendable {
  let time: Double?
  let text: String
  var endTime: Double? = nil

  var revealEnd: Double? { time.map { endTime ?? $0 + 0.28 } }

  func revealProgress(at elapsed: Double) -> Double {
    guard let time, let end = revealEnd else { return 1 }
    guard elapsed + Lyrics.timeTolerance >= time else { return 0 }
    guard elapsed + Lyrics.timeTolerance < end else { return 1 }
    return min(1, max(0, (elapsed - time) / (end - time)))
  }
}

enum Lyrics {
  static let timeTolerance = 0.000_001

  static func transitionDates(in lines: [LyricLine], for track: Track, after now: Date) -> [Date] {
    guard track.playing, let rate = track.playbackRate, rate.isFinite, rate > 0 else { return [] }
    let current = track.elapsed(at: now)
    let timestamps = lines.flatMap { line in
      [line.time]
        + line.segments.flatMap { segment in
          [
            segment.time,
            segment.revealEnd.map { track.duration > 0 ? min($0, track.duration) : $0 },
          ]
          .compactMap { $0 }
        }
    }
    return Set(timestamps).sorted().compactMap { time in
      guard time.isFinite, time > current + timeTolerance,
        track.duration <= 0 || time <= track.duration
      else { return nil }
      let interval = (time - track.position) / rate
      guard interval.isFinite else { return nil }
      return track.sampledAt.addingTimeInterval(interval)
    }
  }

  static func activeIndex(in lines: [LyricLine], at time: Double) -> Int? {
    var lower = 0
    var upper = lines.count
    while lower < upper {
      let middle = lower + (upper - lower) / 2
      if lines[middle].time <= time + timeTolerance {
        lower = middle + 1
      } else {
        upper = middle
      }
    }
    return lower > 0 ? lower - 1 : nil
  }

  static func parse(_ source: String) -> [LyricLine] {
    let pattern = /\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]/
    let offsetPattern = /(?i)\[offset:\s*([+-]?\d+)\s*\]/
    let offset =
      source.firstMatch(of: offsetPattern)
      .flatMap { Double($0.1) }.flatMap { $0.isFinite ? $0 / 1_000 : nil } ?? 0
    var lines: [LyricLine] = []

    let body = source.drop(while: { $0 == "\u{feff}" })
    for row in body.split(whereSeparator: \.isNewline) {
      var content = row.drop(while: \.isWhitespace)
      var timestamps: [Double] = []
      while let match = content.prefixMatch(of: pattern) {
        if let time = timestamp(match.1, match.2, match.3) { timestamps.append(time) }
        content = content[match.range.upperBound...].drop(while: \.isWhitespace)
      }
      guard let first = timestamps.first else { continue }
      let segments = wordSegments(in: content)
      let text = (segments.isEmpty ? String(content) : segments.map(\.text).joined())
        .trimmingCharacters(in: .whitespaces)
      guard !text.isEmpty else { continue }
      for time in timestamps {
        let words = segments.map { segment in
          LyricSegment(
            time: segment.time.map { max(0, $0 + (time - first) + offset) }, text: segment.text,
            endTime: segment.endTime.map { max(0, $0 + (time - first) + offset) })
        }
        lines.append(
          LyricLine(
            id: lines.count, time: max(0, time + offset), text: text,
            segments: words))
      }
    }

    let ordered = lines.sorted { $0.time == $1.time ? $0.id < $1.id : $0.time < $1.time }
    var grouped: [LyricLine] = []
    for line in ordered {
      if let previous = grouped.last, previous.time == line.time {
        if previous.text != line.text {
          grouped[grouped.count - 1] = LyricLine(
            id: previous.id, time: previous.time, text: previous.text + "\n" + line.text)
        }
      } else {
        grouped.append(line)
      }
    }
    return grouped
  }

  private static func wordSegments(in content: Substring) -> [LyricSegment] {
    let tags = content.matches(of: /<(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?>/)
      .filter { timestamp($0.1, $0.2, $0.3) != nil }
    guard let first = tags.first else { return [] }
    var segments: [LyricSegment] = []
    if first.range.lowerBound > content.startIndex {
      segments.append(LyricSegment(time: nil, text: String(content[..<first.range.lowerBound])))
    }
    for (index, tag) in tags.enumerated() {
      let next = index + 1 < tags.count ? tags[index + 1] : nil
      let end = next?.range.lowerBound ?? content.endIndex
      let text = String(content[tag.range.upperBound..<end])
      guard !text.isEmpty else { continue }
      segments.append(
        LyricSegment(
          time: timestamp(tag.1, tag.2, tag.3), text: text,
          endTime: next.flatMap { timestamp($0.1, $0.2, $0.3) }))
    }
    return segments
  }

  private static func timestamp(_ minutes: Substring, _ seconds: Substring, _ part: Substring?)
    -> Double?
  {
    guard let minutes = Double(minutes), let seconds = Double(seconds), seconds < 60 else {
      return nil
    }
    return minutes * 60 + seconds + (part.flatMap { Double("0.\($0)") } ?? 0)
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

struct PrompterScript: Codable, Identifiable, Equatable {
  var id = UUID()
  var title: String
  var body: String

  static let defaultStarter = PrompterScript(
    title: "Welcome to Arclet",
    body:
      "Hi! This is Arclet. It turns the notch on your Mac into a home for your music, files, calendar, notes, and focus timer. Everything you copy stays handy, and your teleprompter follows every word as you speak."
  )
}

enum PrompterMode: String, CaseIterable, Identifiable {
  case scroll = "Scroll"
  case voice = "Voice"

  var id: Self { self }

  var icon: String {
    switch self {
    case .scroll: "text.alignleft"
    case .voice: "waveform"
    }
  }
}

struct PrompterToken: Identifiable, Equatable {
  let id: Int
  let text: String
  let normalized: String
}

struct PrompterLine: Identifiable, Equatable {
  let id: Int
  let tokens: [PrompterToken]
}

enum PrompterWordTracker {
  static func tokens(for script: String) -> [PrompterToken] {
    var result: [PrompterToken] = []
    for paragraph in script.split(whereSeparator: \.isNewline) {
      for raw in paragraph.split(whereSeparator: \.isWhitespace) {
        let word = String(raw)
        let norm = PrompterText.words(word).joined()
        result.append(PrompterToken(id: result.count, text: word, normalized: norm))
      }
    }
    return result
  }

  static func lines(from tokens: [PrompterToken], maxCharacters: Int = 52) -> [PrompterLine] {
    guard !tokens.isEmpty else { return [] }
    var result: [PrompterLine] = []
    var current: [PrompterToken] = []
    var charCount = 0

    for token in tokens {
      let nextLength = current.isEmpty ? token.text.count : charCount + 1 + token.text.count
      if !current.isEmpty && nextLength > maxCharacters {
        result.append(PrompterLine(id: result.count, tokens: current))
        current = [token]
        charCount = token.text.count
      } else {
        current.append(token)
        charCount = nextLength
      }
    }
    if !current.isEmpty {
      result.append(PrompterLine(id: result.count, tokens: current))
    }
    return result
  }

  static func lineID(forWord index: Int, in lines: [PrompterLine]) -> Int? {
    lines.first { line in line.tokens.contains { $0.id == index } }?.id
  }

  static func advanceWordIndex(
    transcript: String, tokens: [PrompterToken], from currentIndex: Int
  ) -> Int? {
    guard !tokens.isEmpty, currentIndex < tokens.count else { return nil }
    let spoken = PrompterText.words(transcript)
    guard let lastSpoken = spoken.last, !lastSpoken.isEmpty else { return nil }

    let start = max(0, currentIndex)
    if spoken.count >= 2 {
      let prevSpoken = spoken[spoken.count - 2]
      let pairEnd = min(tokens.count - 2, start + 10)
      if start <= pairEnd {
        for i in start...pairEnd {
          if tokens[i].normalized == prevSpoken && tokens[i + 1].normalized == lastSpoken {
            return min(tokens.count - 1, i + 2)
          }
        }
      }
    }

    let singleEnd = min(tokens.count - 1, start + 4)
    if start <= singleEnd {
      for i in start...singleEnd {
        if !tokens[i].normalized.isEmpty && tokens[i].normalized == lastSpoken {
          return min(tokens.count - 1, i + 1)
        }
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

extension PrompterText {
  static func follow(transcript: String, lines: [String], from index: Int) -> Int? {
    guard lines.indices.contains(index) else { return nil }
    let spoken = words(transcript)
    guard spoken.count >= 2 else { return nil }
    let last = min(lines.count - 1, index + 3)
    for candidate in (index...last).reversed() {
      let expected = words(lines[candidate])
      let count = min(4, expected.count, spoken.count)
      guard count >= 2 else { continue }
      let phrase = Array(spoken.suffix(count))
      if candidate < lines.count - 1, Array(expected.suffix(count)) == phrase {
        return candidate + 1
      }
      if candidate > index, expected.windows(of: count).contains(phrase) { return candidate }
    }
    return nil
  }
}

extension Array where Element == String {
  fileprivate func windows(of length: Int) -> [[String]] {
    guard length > 0, length <= count else { return [] }
    return (0...count - length).map { Array(self[$0..<$0 + length]) }
  }
}

struct NotchPhase {
  let progress: CGFloat

  init(progress: CGFloat) {
    self.progress = min(1, max(0, progress))
  }

  func width(from start: CGFloat, to end: CGFloat) -> CGFloat {
    start + (end - start) * (progress + 0.58 * progress * (1 - progress))
  }

  func height(from start: CGFloat, to end: CGFloat) -> CGFloat {
    start + (end - start) * (progress - 0.42 * progress * (1 - progress))
  }

  var chipOpacity: Double { 1 - fade(from: 0.03, to: 0.28) }
  var chipScale: CGFloat { 1 - 0.12 * CGFloat(1 - chipOpacity) }
  var panelOpacity: Double { fade(from: 0.20, to: 0.73) }
  var glassOpacity: Double { fade(from: 0.08, to: 0.76) }
  var contentScale: CGFloat { 0.945 + 0.055 * CGFloat(fade(from: 0.14, to: 0.86)) }
  var contentOffset: CGFloat { -14 * CGFloat(1 - fade(from: 0.10, to: 0.88)) }
  var rimPulse: Double { sin(Double(progress) * .pi) * 0.24 }

  private func fade(from start: CGFloat, to end: CGFloat) -> Double {
    let position = min(1, max(0, (progress - start) / (end - start)))
    return Double(position * position * (3 - 2 * position))
  }
}

enum NotchDragPhysics {
  static func pullProgress(
    translationY: CGFloat, maxTravel: CGFloat, resistance: CGFloat = 1
  ) -> CGFloat {
    guard translationY > 0, maxTravel > 0 else { return 0 }
    let factor = max(0.35, resistance)
    let normalized = translationY / (maxTravel * factor)
    return min(1, normalized / (1 + normalized * 0.65))
  }

  static func collapseProgress(
    translationY: CGFloat, maxTravel: CGFloat, resistance: CGFloat = 1
  ) -> CGFloat {
    guard translationY < 0, maxTravel > 0 else { return 1 }
    let factor = max(0.35, resistance)
    let normalized = (-translationY) / (maxTravel * factor)
    let drop = normalized / (1 + normalized * 0.45)
    return max(0.06, 1 - drop)
  }

  static func shouldCommitOpen(progress: CGFloat, velocityY: CGFloat) -> Bool {
    progress >= 0.26 || velocityY >= 240
  }

  static func shouldCommitClose(progress: CGFloat, velocityY: CGFloat) -> Bool {
    progress <= 0.76 || velocityY <= -240
  }
}

struct NotchHover {
  private var outsideSince: TimeInterval?
  private var inhibited = false
  private var waitingForPointer = false

  mutating func shouldOpen(insideChip: Bool, insideRearmArea: Bool, hoverEnabled: Bool) -> Bool {
    if !insideRearmArea { inhibited = false }
    return hoverEnabled && insideChip && !inhibited
  }

  mutating func shouldClose(insidePanel: Bool, heldOpen: Bool, at time: TimeInterval) -> Bool {
    if insidePanel { waitingForPointer = false }
    guard !insidePanel, !heldOpen, !waitingForPointer else {
      resetExit()
      return false
    }
    if let outsideSince { return time >= outsideSince + 0.18 }
    outsideSince = time
    return false
  }

  mutating func opened(waitingForPointer: Bool) {
    self.waitingForPointer = waitingForPointer
    resetExit()
  }

  mutating func closed(manually: Bool) {
    inhibited = manually
    waitingForPointer = false
    resetExit()
  }

  mutating func resetExit() { outsideSince = nil }
}
