import AppKit
import Observation
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
@Observable
final class Workspace {
  private let defaults: UserDefaults
  let media: MediaController
  let agenda = AgendaController()
  let mirror = CameraController()
  let speech = SpeechController()
  let audio = AudioOutputs()
  let appAudioMixer = AppAudioMixer()
  let brightness = DisplayBrightness()
  let converter = ConversionController()
  let agentUsage = AgentUsageController()
  let systemMonitor = SystemMonitorController()

  var tab: WorkspaceTab = .home
  var mediaPresentation: MediaPresentation = .player
  var tool: ToolPage = .notes
  var expanded = false
  var dragProgress: CGFloat?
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
  var pickedColors: [PickedColor] = [] { didSet { save(pickedColors, "pickedColors") } }
  var files: [ShelfItem] = [] { didSet { save(files, "files") } }
  var tasks: [TaskItem] = [] { didSet { save(tasks, "tasks") } }
  var timer = TimerState() { didSet { save(timer, "timer") } }
  var stopwatch = StopwatchState() { didSet { save(stopwatch, "stopwatch") } }
  var completedFocusSessions = 0 {
    didSet { defaults.set(completedFocusSessions, forKey: "completedFocusSessions") }
  }
  var focusMinutes = 25 { didSet { defaults.set(focusMinutes, forKey: "focusMinutes") } }
  var breakMinutes = 5 { didSet { defaults.set(breakMinutes, forKey: "breakMinutes") } }
  var longBreakMinutes = 15 {
    didSet { defaults.set(longBreakMinutes, forKey: "longBreakMinutes") }
  }
  var notes = "" { didSet { defaults.set(notes, forKey: "notes") } }
  var script = "" {
    didSet {
      defaults.set(script, forKey: "script")
      if !syncingScript,
        let index = prompterScripts.firstIndex(where: { $0.id == selectedScriptID })
      {
        prompterScripts[index].body = script
      }
    }
  }
  var prompterScripts: [PrompterScript] = [] { didSet { save(prompterScripts, "prompterScripts") } }
  var selectedScriptID: UUID? {
    didSet {
      if let selectedScriptID {
        defaults.set(selectedScriptID.uuidString, forKey: "selectedScriptID")
      }
    }
  }
  var prompterMode: PrompterMode = .voice {
    didSet { defaults.set(prompterMode.rawValue, forKey: "prompterMode") }
  }
  var prompterFontStep = 2 {
    didSet { defaults.set(prompterFontStep, forKey: "prompterFontStep") }
  }
  var shortcuts: [String] = [] { didSet { defaults.set(shortcuts, forKey: "shortcuts") } }
  var speed = 125.0 { didSet { defaults.set(speed, forKey: "speed") } }
  private var syncingScript = false
  var accent: Accent = .silver { didSet { defaults.set(accent.rawValue, forKey: "accent") } }
  var customAccent: BackdropRGB? {
    didSet { defaults.set(customAccent?.hex, forKey: "customAccent") }
  }
  var panelCustomization = PanelCustomization() {
    didSet { save(panelCustomization, "panelCustomization") }
  }
  var mirrorCustomization = MirrorCustomization() {
    didSet {
      save(mirrorCustomization, "mirrorCustomization")
      mirror.customization = mirrorCustomization
    }
  }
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
  var motionProfile: MotionProfile = .balanced {
    didSet { defaults.set(motionProfile.rawValue, forKey: "motionProfile") }
  }
  var motionFriction: MotionFriction = .balanced {
    didSet { defaults.set(motionFriction.rawValue, forKey: "motionFriction") }
  }
  var rememberSection = false {
    didSet {
      defaults.set(rememberSection, forKey: "rememberSection")
      if rememberSection {
        defaults.set(tab.rawValue, forKey: "lastSection")
      } else {
        defaults.removeObject(forKey: "lastSection")
      }
    }
  }
  var automaticallyStartBreak = false {
    didSet { defaults.set(automaticallyStartBreak, forKey: "automaticallyStartBreak") }
  }
  var reactiveWave = false {
    didSet { defaults.set(reactiveWave, forKey: "reactiveWave") }
  }
  var showPausedTrack = true {
    didSet { defaults.set(showPausedTrack, forKey: "showPausedTrack") }
  }
  var showNotchLyrics = true {
    didSet { defaults.set(showNotchLyrics, forKey: "showNotchLyrics") }
  }
  var floatingPlayerVisible = false {
    didSet {
      if floatingPlayerVisible != oldValue { onFloatingPlayerChanged?(floatingPlayerVisible) }
    }
  }
  var floatingLyricsVisible = false
  var showLockScreenPlayer = false {
    didSet { defaults.set(showLockScreenPlayer, forKey: "showLockScreenPlayer") }
  }
  var showLockScreenLyrics = true {
    didSet { defaults.set(showLockScreenLyrics, forKey: "showLockScreenLyrics") }
  }
  var lockScreenPlayerMessage: String?
  var showMediaOutputPicker = true {
    didSet { defaults.set(showMediaOutputPicker, forKey: "showMediaOutputPicker") }
  }
  var trackpadFeedback = true {
    didSet { defaults.set(trackpadFeedback, forKey: "trackpadFeedback") }
  }
  var showLive = true { didSet { defaults.set(showLive, forKey: "showLive") } }
  var showEventCountdown = true {
    didSet { defaults.set(showEventCountdown, forKey: "showEventCountdown") }
  }
  var trackClipboard = false {
    didSet {
      defaults.set(trackClipboard, forKey: "trackClipboard")
      clipboardChange = NSPasteboard.general.changeCount
      if !trackClipboard { clipboard.removeAll() }
    }
  }
  var loginStatus = SMAppService.mainApp.status
  var volumeHUDVisible = false
  var powerHUD: PowerHUDState?
  var compactNotice: NotchNotice?
  var lowBatteryAlert: LowBatteryLevel?

  var lowBatteryNotice: NotchNotice? {
    guard let lowBatteryAlert, let battery, !battery.pluggedIn else { return nil }
    return .lowBattery(lowBatteryAlert, percent: battery.percent)
  }

  var visibleCompactNotice: NotchNotice? { lowBatteryNotice ?? compactNotice }
  var onSoundChanged: (@MainActor () -> Void)?
  var onFloatingPlayerChanged: (@MainActor (Bool) -> Void)?
  private var clipboardChange = NSPasteboard.general.changeCount
  private var noticeTask: Task<Void, Never>?
  private var volumeHUDTask: Task<Void, Never>?

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    media = MediaController(defaults: defaults)
    background = BackdropPreferences(defaults: defaults)
    notes = defaults.string(forKey: "notes") ?? ""
    let savedScripts = Self.load([PrompterScript].self, "prompterScripts", defaults)
    let legacyScript = defaults.string(forKey: "script")
    if let savedScripts, !savedScripts.isEmpty {
      prompterScripts = savedScripts
    } else if let legacyScript,
      !legacyScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
      prompterScripts = [PrompterScript(title: "My Script", body: legacyScript)]
    } else {
      prompterScripts = [PrompterScript.defaultStarter]
    }
    let storedID = defaults.string(forKey: "selectedScriptID").flatMap(UUID.init(uuidString:))
    let activeScript =
      prompterScripts.first { $0.id == storedID } ?? prompterScripts.first
      ?? PrompterScript.defaultStarter
    selectedScriptID = activeScript.id
    syncingScript = true
    script = activeScript.body
    syncingScript = false
    prompterMode =
      defaults.string(forKey: "prompterMode").flatMap(PrompterMode.init(rawValue:)) ?? .voice
    let storedFontStep = defaults.object(forKey: "prompterFontStep") as? Int ?? 2
    prompterFontStep = min(3, max(1, storedFontStep))
    shortcuts = defaults.stringArray(forKey: "shortcuts") ?? []
    speed = max(60, min(250, defaults.object(forKey: "speed") as? Double ?? 125))
    accent = defaults.string(forKey: "accent").flatMap(Accent.init(rawValue:)) ?? .silver
    customAccent = defaults.string(forKey: "customAccent").flatMap(BackdropRGB.init(hex:))
    panelCustomization =
      Self.load(PanelCustomization.self, "panelCustomization", defaults) ?? PanelCustomization()
    mirrorCustomization =
      Self.load(MirrorCustomization.self, "mirrorCustomization", defaults) ?? MirrorCustomization()
    mirror.customization = mirrorCustomization
    density = defaults.string(forKey: "density").flatMap(PanelDensity.init(rawValue:)) ?? .standard
    surface = defaults.string(forKey: "glassFinish").flatMap(Surface.init(rawValue:)) ?? .frosted
    trigger = defaults.string(forKey: "trigger").flatMap(Trigger.init(rawValue:)) ?? .hover
    displayID = defaults.integer(forKey: "displayID")
    horizontalOffset = max(-80, min(80, defaults.double(forKey: "horizontalOffset")))
    reduceMotion = defaults.bool(forKey: "reduceMotion")
    motionProfile =
      defaults.string(forKey: "motionProfile").flatMap(MotionProfile.init(rawValue:)) ?? .balanced
    motionFriction =
      defaults.string(forKey: "motionFriction").flatMap(MotionFriction.init(rawValue:)) ?? .balanced
    let restoresSection = defaults.bool(forKey: "rememberSection")
    if restoresSection,
      let remembered = defaults.string(forKey: "lastSection").flatMap(WorkspaceTab.init(rawValue:))
    {
      tab = remembered
    }
    rememberSection = restoresSection
    automaticallyStartBreak = defaults.bool(forKey: "automaticallyStartBreak")
    reactiveWave = defaults.bool(forKey: "reactiveWave")
    showPausedTrack = defaults.object(forKey: "showPausedTrack") as? Bool ?? true
    showNotchLyrics = defaults.object(forKey: "showNotchLyrics") as? Bool ?? true
    showLockScreenPlayer = defaults.bool(forKey: "showLockScreenPlayer")
    showLockScreenLyrics = defaults.object(forKey: "showLockScreenLyrics") as? Bool ?? true
    showMediaOutputPicker = defaults.object(forKey: "showMediaOutputPicker") as? Bool ?? true
    trackpadFeedback = defaults.object(forKey: "trackpadFeedback") as? Bool ?? true
    showLive = defaults.object(forKey: "showLive") as? Bool ?? true
    showEventCountdown = defaults.object(forKey: "showEventCountdown") as? Bool ?? true
    trackClipboard = defaults.bool(forKey: "trackClipboard")
    pickedColors = Self.load([PickedColor].self, "pickedColors", defaults) ?? []
    files = Self.load([ShelfItem].self, "files", defaults) ?? []
    tasks = Self.load([TaskItem].self, "tasks", defaults) ?? []
    timer = Self.load(TimerState.self, "timer", defaults) ?? TimerState()
    stopwatch = Self.load(StopwatchState.self, "stopwatch", defaults) ?? StopwatchState()
    completedFocusSessions = defaults.integer(forKey: "completedFocusSessions")
    focusMinutes = defaults.object(forKey: "focusMinutes") as? Int ?? 25
    breakMinutes = defaults.object(forKey: "breakMinutes") as? Int ?? 5
    longBreakMinutes = defaults.object(forKey: "longBreakMinutes") as? Int ?? 15
    audio.onVolumeChanged = { [weak self] in self?.showVolumeHUD() }
  }

  private func showVolumeHUD() {
    volumeHUDVisible = true
    onSoundChanged?()
    volumeHUDTask?.cancel()
    volumeHUDTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(1.6))
      guard !Task.isCancelled else { return }
      self?.volumeHUDVisible = false
    }
  }

  var upcomingEventCountdown: UpcomingEventCountdown? {
    showEventCountdown ? agenda.upcomingCountdown(at: date) : nil
  }

  func showsCompact(_ item: CompactItem) -> Bool {
    showLive && panelCustomization.compactItems.contains(item)
  }

  var compactPower: PowerHUDState? { showsCompact(.power) ? powerHUD : nil }

  var compactArtworkTrack: Track? {
    guard showsCompact(.playback), let track = media.track, track.playing || showPausedTrack
    else { return nil }
    return track
  }

  var compactLyrics: (track: Track, lines: [LyricLine])? {
    guard showNotchLyrics, compactPower == nil, visibleCompactNotice == nil,
      let track = compactArtworkTrack, track.playbackRate != nil, !track.needsBrowserSetup,
      case .synced(let lines, _) = media.lyricController.state, !lines.isEmpty
    else { return nil }
    return (track, lines)
  }

  var hasCompactBottomRow: Bool { visibleCompactNotice != nil || compactLyrics != nil }

  var compactIndicator: CompactIndicator? {
    guard showLive else { return nil }
    if let power = compactPower { return .power(power) }
    if let event = upcomingEventCountdown { return .calendar(event) }
    if showsCompact(.volume), volumeHUDVisible, audio.volumeControlSupported { return .volume }
    if showsCompact(.timer), timer.deadline != nil { return .timer }
    if showsCompact(.stopwatch), stopwatch.running { return .stopwatch }
    if showsCompact(.playback), let track = media.track, track.playing { return .playback(track) }
    return nil
  }

  func tick(at now: Date = Date()) {
    let currentDay = Calendar.current.startOfDay(for: now)
    if day != currentDay {
      day = currentDay
      agenda.refresh()
    }
    let hasEventCountdown =
      showEventCountdown
      && (agenda.upcomingCountdown(at: now) != nil || agenda.upcomingCountdown(at: date) != nil
        || compactNotice?.isCalendar == true)
    if timer.deadline != nil || hasEventCountdown || stopwatch.running
      || expanded && (media.track?.playing == true || now.timeIntervalSince(date) >= 60)
    {
      date = now
    }
    if timer.deadline != nil, timer.seconds(at: now) == 0 {
      let completed = timer.mode
      let startsBreak = completed == .focus && automaticallyStartBreak
      if completed == .focus { completedFocusSessions += 1 }
      timer.finishIfNeeded(
        at: now, automaticBreakMinutes: startsBreak ? minutes(for: .shortBreak) : nil)
      (NSSound(named: "Glass") ?? NSSound(named: "Ping"))?.play()
      if startsBreak {
        announce("Focus complete. Break started.")
      } else {
        announce(completed == .focus ? "Focus session complete." : "Break complete.")
      }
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

  func select(_ newTab: WorkspaceTab, tool: ToolPage? = nil, animated: Bool = true) {
    if newTab != tab {
      if newTab != .media { mediaPresentation = .player }
      animateTabChange = animated
      if rememberSection { defaults.set(newTab.rawValue, forKey: "lastSection") }
    }
    if tab == .tools && (newTab != .tools || tool != nil && tool != self.tool) {
      stopCapture()
    }
    if let tool { self.tool = tool }
    tab = newTab
    if newTab == .calendar { agenda.refresh() }
    if newTab == .media {
      media.refresh()
      audio.refresh()
    }
  }

  func stopCapture() {
    mirror.stop()
    speech.stop()
  }

  func minutes(for mode: TimerMode) -> Int {
    switch mode {
    case .focus: focusMinutes
    case .shortBreak: breakMinutes
    case .longBreak: longBreakMinutes
    }
  }

  func setMinutes(_ minutes: Int, mode: TimerMode) {
    let value = min(180, max(1, minutes))
    switch mode {
    case .focus: focusMinutes = value
    case .shortBreak: breakMinutes = value
    case .longBreak: longBreakMinutes = value
    }
    if mode == timer.mode, timer.deadline == nil, timer.remaining == timer.total { resetTimer() }
  }

  func setTimerMode(_ mode: TimerMode) { timer.reset(mode: mode, minutes: minutes(for: mode)) }

  func resetTimer() { setTimerMode(timer.mode) }

  func toggleTimer() {
    date = Date()
    if timer.deadline == nil { timer.start(at: date) } else { timer.pause(at: date) }
  }

  func adjustTimer(remaining: Int) {
    date = Date()
    timer.adjust(remaining: remaining, at: date)
  }

  var timerText: String { Self.clockText(timer.seconds(at: date)) }

  static func clockText(_ seconds: Int) -> String {
    let seconds = max(0, seconds)
    return String(format: "%02d:%02d", seconds / 60, seconds % 60)
  }

  func addTask(_ input: String) {
    let title = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, tasks.count < 300 else { return }
    tasks.append(TaskItem(title: String(title.prefix(200))))
  }

  func setTaskCompletion(_ id: UUID, done: Bool) {
    guard let index = tasks.firstIndex(where: { $0.id == id }), tasks[index].done != done else {
      return
    }
    tasks[index].done = done
  }

  func removeTask(_ id: UUID) { tasks.removeAll { $0.id == id } }

  func addFiles(_ urls: [URL]) {
    var paths = Set(files.map { $0.url.standardizedFileURL.path })
    let room = max(0, 150 - files.count)
    let additions = urls.filter { url in
      url.isFileURL && FileManager.default.fileExists(atPath: url.path)
        && paths.insert(url.standardizedFileURL.path).inserted
    }.prefix(room)
    guard !additions.isEmpty else {
      announce(room == 0 ? "The shelf holds up to 150 items." : "No new files to add.")
      return
    }
    files.insert(contentsOf: additions.map(ShelfItem.init), at: 0)
    announce(
      additions.count == 1
        ? "Added to your shelf." : "Added \(additions.count) items to your shelf.")
  }

  func receiveFiles(_ urls: [URL], at target: FileDropTarget) {
    guard !urls.isEmpty else {
      announce("The dropped files could not be read.")
      return
    }
    switch target {
    case .store:
      addFiles(urls)
    case .convert:
      guard !converter.running else {
        announce("Wait for the current conversion to finish.")
        return
      }
      do {
        converter.select(try target.conversionSource(from: urls))
      } catch {
        announce(error.localizedDescription)
      }
    }
  }

  func chooseFiles() {
    let dialog = NSOpenPanel()
    dialog.canChooseDirectories = true
    dialog.allowsMultipleSelection = true
    FileDialog.show(dialog) { [weak self] response in
      if response == .OK { self?.addFiles(dialog.urls) }
    }
  }

  func removeFile(_ id: UUID) { files.removeAll { $0.id == id } }

  func clearShelf() {
    guard !files.isEmpty else { return }
    files.removeAll()
    announce("Cleared shelf.")
  }

  func copyFile(_ url: URL) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.writeObjects([url as NSURL])
    clipboardChange = pasteboard.changeCount
    announce("Copied \(url.lastPathComponent).")
  }

  func toggleStopwatch() {
    date = Date()
    stopwatch.toggle(at: date)
  }

  func lapStopwatch() {
    date = Date()
    stopwatch.recordLap(at: date)
  }

  func resetStopwatch() {
    date = Date()
    stopwatch.reset()
  }

  func sampleScreenColor() {
    NSColorSampler().show { [weak self] selected in
      guard let srgb = selected?.usingColorSpace(.sRGB) else { return }
      let picked = PickedColor(
        red: Double(srgb.redComponent),
        green: Double(srgb.greenComponent),
        blue: Double(srgb.blueComponent))
      Task { @MainActor in
        self?.recordPickedColor(picked)
        self?.copy(picked.hex)
        self?.announce("Copied \(picked.hex)")
      }
    }
  }

  func recordPickedColor(_ color: PickedColor) {
    pickedColors.removeAll { $0.hex == color.hex }
    pickedColors.insert(color, at: 0)
    if pickedColors.count > 16 { pickedColors.removeLast() }
  }

  func removePickedColor(_ id: UUID) { pickedColors.removeAll { $0.id == id } }

  var currentPrompterScript: PrompterScript {
    prompterScripts.first { $0.id == selectedScriptID } ?? prompterScripts.first
      ?? PrompterScript.defaultStarter
  }

  func selectPrompterScript(_ id: UUID) {
    guard let target = prompterScripts.first(where: { $0.id == id }) else { return }
    selectedScriptID = target.id
    syncingScript = true
    script = target.body
    syncingScript = false
  }

  func addPrompterScript(title: String, body: String) {
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let created = PrompterScript(
      title: cleanTitle.isEmpty ? "Script \(prompterScripts.count + 1)" : cleanTitle,
      body: body)
    prompterScripts.insert(created, at: 0)
    selectPrompterScript(created.id)
  }

  func renameCurrentPrompterScript(_ rawTitle: String) {
    let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty,
      let index = prompterScripts.firstIndex(where: { $0.id == selectedScriptID })
    else { return }
    prompterScripts[index].title = String(title.prefix(60))
  }

  func deleteCurrentPrompterScript() {
    guard prompterScripts.count > 1, let id = selectedScriptID else { return }
    prompterScripts.removeAll { $0.id == id }
    if let first = prompterScripts.first {
      selectPrompterScript(first.id)
    }
  }

  func addShortcut(_ raw: String) {
    let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name.count <= 200, !shortcuts.contains(name), shortcuts.count < 30 else {
      return
    }
    shortcuts.append(name)
  }

  func runShortcut(_ name: String) {
    var url = URLComponents()
    url.scheme = "shortcuts"
    url.host = "run-shortcut"
    url.queryItems = [.init(name: "name", value: name)]
    if let url = url.url, !NSWorkspace.shared.open(url) {
      announce("Shortcuts could not be opened.")
    }
  }

  func copy(_ text: String) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
    clipboardChange = pasteboard.changeCount
    announce("Copied to the clipboard.")
  }

  private func sampleClipboard() {
    let pasteboard = NSPasteboard.general
    guard clipboardChange != pasteboard.changeCount else { return }
    clipboardChange = pasteboard.changeCount
    let excluded = [
      "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
      "org.nspasteboard.AutoGeneratedType",
    ]
    guard !excluded.contains(where: { pasteboard.types?.contains(.init($0)) == true }),
      let text = pasteboard.string(forType: .string),
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      text.utf8.count <= 64_000
    else { return }
    clipboard.removeAll { $0.text == text && !$0.pinned }
    guard !clipboard.contains(where: { $0.text == text && $0.pinned }) else { return }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let hexColor = trimmed.count <= 9 ? BackdropRGB(hex: trimmed) : nil
    let linkURL = ClipboardItem.detectURL(in: trimmed)
    let insertIndex = clipboard.firstIndex(where: { !$0.pinned }) ?? clipboard.count
    clipboard.insert(
      ClipboardItem(text: text, date: Date(), hexColor: hexColor, linkURL: linkURL),
      at: insertIndex)
    if clipboard.count > 25, let lastUnpinned = clipboard.lastIndex(where: { !$0.pinned }) {
      clipboard.remove(at: lastUnpinned)
    }
  }

  func togglePinClipboard(_ id: UUID) {
    guard let index = clipboard.firstIndex(where: { $0.id == id }) else { return }
    clipboard[index].pinned.toggle()
    let pinned = clipboard.filter(\.pinned)
    let unpinned = clipboard.filter { !$0.pinned }
    clipboard = pinned + unpinned
  }

  func clearUnpinnedClipboard() {
    clipboard.removeAll { !$0.pinned }
  }

  func toggleLogin(_ enabled: Bool) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      loginStatus = SMAppService.mainApp.status
      if loginStatus == .requiresApproval {
        announce("Allow Arclet in System Settings → Login Items.")
      }
    } catch {
      loginStatus = SMAppService.mainApp.status
      announce("macOS could not change the launch at login setting.")
    }
  }

  func announce(_ message: String) {
    notification = message
    noticeTask?.cancel()
    noticeTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(3.8))
      guard !Task.isCancelled else { return }
      self?.notification = nil
    }
  }

  private func save<T: Encodable>(_ value: T, _ key: String) {
    do { defaults.set(try JSONEncoder().encode(value), forKey: key) } catch {
      announce("A local change could not be saved.")
    }
  }

  private static func load<T: Decodable>(_ type: T.Type, _ key: String, _ defaults: UserDefaults)
    -> T?
  {
    guard let data = defaults.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
  }
}

struct DisplayChoice: Identifiable {
  let id: Int
  let name: String
}

struct ClipboardItem: Identifiable {
  let id = UUID()
  let text: String
  let date: Date
  var pinned = false
  var hexColor: BackdropRGB? = nil
  var linkURL: URL? = nil

  static func detectURL(in trimmed: String) -> URL? {
    guard !trimmed.contains(where: \.isWhitespace),
      let url = URL(string: trimmed),
      let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
      let host = url.host, !host.isEmpty
    else { return nil }
    return url
  }
}
