import AppKit
import Observation
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
@Observable
final class Workspace {
  private let defaults: UserDefaults
  let media = MediaController()
  let agenda = AgendaController()
  let mirror = CameraController()
  let speech = SpeechController()
  let audio = AudioOutputs()
  let converter = ConversionController()

  var tab: WorkspaceTab = .home
  var tool: ToolPage = .notes
  var expanded = false
  private(set) var animateTabChange = true
  var pinned = false
  var popoverOpen = false
  var screenChoices: [DisplayChoice] = []
  var notification: String?
  var keyboardAvailable = true
  var date = Date()
  var day = Calendar.current.startOfDay(for: Date())
  var battery: BatteryStatus?
  var clipboard: [ClipboardItem] = []
  var files: [ShelfItem] = [] { didSet { save(files, "files") } }
  var tasks: [TaskItem] = [] { didSet { save(tasks, "tasks") } }
  var timer = TimerState() { didSet { save(timer, "timer") } }
  var focusMinutes = 25 { didSet { defaults.set(focusMinutes, forKey: "focusMinutes") } }
  var breakMinutes = 5 { didSet { defaults.set(breakMinutes, forKey: "breakMinutes") } }
  var longBreakMinutes = 15 {
    didSet { defaults.set(longBreakMinutes, forKey: "longBreakMinutes") }
  }
  var notes = "" { didSet { defaults.set(notes, forKey: "notes") } }
  var script = "" { didSet { defaults.set(script, forKey: "script") } }
  var shortcuts: [String] = [] { didSet { defaults.set(shortcuts, forKey: "shortcuts") } }
  var speed = 125.0 { didSet { defaults.set(speed, forKey: "speed") } }
  var accent: Accent = .silver { didSet { defaults.set(accent.rawValue, forKey: "accent") } }
  var density: PanelDensity = .standard {
    didSet { defaults.set(density.rawValue, forKey: "density") }
  }
  let background: BackdropPreferences
  var surface: Surface = .frosted {
    didSet { defaults.set(surface.rawValue, forKey: "glassFinish") }
  }
  var trigger: Trigger = .hover { didSet { defaults.set(trigger.rawValue, forKey: "trigger") } }
  var displayID = 0 { didSet { defaults.set(displayID, forKey: "displayID") } }
  var horizontalOffset = 0.0 {
    didSet { defaults.set(horizontalOffset, forKey: "horizontalOffset") }
  }
  var reduceMotion = false { didSet { defaults.set(reduceMotion, forKey: "reduceMotion") } }
  var reactiveWave = false {
    didSet { defaults.set(reactiveWave, forKey: "reactiveWave") }
  }
  var trackpadFeedback = true {
    didSet { defaults.set(trackpadFeedback, forKey: "trackpadFeedback") }
  }
  var showLive = true { didSet { defaults.set(showLive, forKey: "showLive") } }
  var trackClipboard = false {
    didSet {
      defaults.set(trackClipboard, forKey: "trackClipboard")
      clipboardChange = NSPasteboard.general.changeCount
      if !trackClipboard { clipboard.removeAll() }
    }
  }
  var loginStatus = SMAppService.mainApp.status
  private var clipboardChange = NSPasteboard.general.changeCount
  private var noticeTask: Task<Void, Never>?

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    background = BackdropPreferences(defaults: defaults)
    notes = defaults.string(forKey: "notes") ?? ""
    script = defaults.string(forKey: "script") ?? ""
    shortcuts = defaults.stringArray(forKey: "shortcuts") ?? []
    speed = max(60, min(250, defaults.object(forKey: "speed") as? Double ?? 125))
    accent = defaults.string(forKey: "accent").flatMap(Accent.init(rawValue:)) ?? .silver
    density = defaults.string(forKey: "density").flatMap(PanelDensity.init(rawValue:)) ?? .standard
    surface = defaults.string(forKey: "glassFinish").flatMap(Surface.init(rawValue:)) ?? .frosted
    trigger = defaults.string(forKey: "trigger").flatMap(Trigger.init(rawValue:)) ?? .hover
    displayID = defaults.integer(forKey: "displayID")
    horizontalOffset = max(-80, min(80, defaults.double(forKey: "horizontalOffset")))
    reduceMotion = defaults.bool(forKey: "reduceMotion")
    reactiveWave = defaults.bool(forKey: "reactiveWave")
    trackpadFeedback = defaults.object(forKey: "trackpadFeedback") as? Bool ?? true
    showLive = defaults.object(forKey: "showLive") as? Bool ?? true
    trackClipboard = defaults.bool(forKey: "trackClipboard")
    files = Self.load([ShelfItem].self, "files", defaults) ?? []
    tasks = Self.load([TaskItem].self, "tasks", defaults) ?? []
    timer = Self.load(TimerState.self, "timer", defaults) ?? TimerState()
    focusMinutes = defaults.object(forKey: "focusMinutes") as? Int ?? 25
    breakMinutes = defaults.object(forKey: "breakMinutes") as? Int ?? 5
    longBreakMinutes = defaults.object(forKey: "longBreakMinutes") as? Int ?? 15
  }

  func tick() {
    let now = Date()
    if timer.deadline != nil
      || expanded && (media.track?.playing == true || now.timeIntervalSince(date) >= 60)
    {
      date = now
    }
    if expanded {
      let currentDay = Calendar.current.startOfDay(for: now)
      if day != currentDay {
        day = currentDay
        agenda.refresh()
      }
    }
    if timer.deadline != nil, timer.seconds(at: now) == 0 {
      timer.finishIfNeeded(at: now)
      (NSSound(named: "Glass") ?? NSSound(named: "Ping"))?.play()
      announce(timer.mode == .focus ? "Focus session complete." : "Break complete.")
    }
    if trackClipboard { sampleClipboard() }
  }

  func refresh() {
    date = Date()
    day = Calendar.current.startOfDay(for: date)
    battery = BatteryStatus.current()
    agenda.refreshAccess()
    media.refresh()
    audio.refresh()
    loginStatus = SMAppService.mainApp.status
  }

