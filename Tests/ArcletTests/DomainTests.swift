import AppKit
import PDFKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func hardwarePanelStaysAnchoredToOffCenterCutout() {
  let screen = CGRect(x: -1_500, y: -150, width: 1_500, height: 900)
  let left = CGRect(x: -1_500, y: 714, width: 630, height: 36)
  let right = CGRect(x: -661, y: 714, width: 661, height: 36)
  let geometry = NotchGeometry(screen: screen, left: left, right: right, safeTop: 36)
  #expect(geometry.cutoutWidth == 209)
  #expect(geometry.compactHeight == 36)
  let compact = geometry.frame(width: 291, height: 36)
  let expanded = geometry.frame(width: 650, height: 348)
  #expect(compact.midX == -765.5)
  #expect(expanded.midX == compact.midX)
  #expect(compact.maxY == 750)
  #expect(expanded.maxY == 750)
}

@Test
func virtualNotchUsesDisplayBoundsAndClampsLargeWindows() {
  let screen = CGRect(x: 1_500, y: 180, width: 420, height: 320)
  let geometry = NotchGeometry(screen: screen, left: nil, right: nil, safeTop: 0)
  #expect(geometry.cutoutWidth == nil)
  #expect(geometry.frame(width: 150, height: 30, offset: 25).midX == 1_735)
  #expect(
    geometry.frame(width: 650, height: 390, offset: 400)
      == CGRect(x: 1_500, y: 180, width: 420, height: 314))
}

@Test
func timerSurvivesPauseAndFinishesOnlyOnceAfterSleep() throws {
  let morning = Date(timeIntervalSince1970: 10_000)
  var state = TimerState()
  state.reset(mode: .shortBreak, minutes: 1)
  state.start(at: morning)
  state.pause(at: morning.addingTimeInterval(19.3))
  #expect(state.seconds(at: morning.addingTimeInterval(40)) == 41)
  state.start(at: morning.addingTimeInterval(40))
  let persisted = try JSONEncoder().encode(state)
  var restored = try JSONDecoder().decode(TimerState.self, from: persisted)
  #expect(restored.seconds(at: morning.addingTimeInterval(79)) == 2)
  let finished = restored.finishIfNeeded(at: morning.addingTimeInterval(600))
  let finishedAgain = restored.finishIfNeeded(at: morning.addingTimeInterval(601))
  #expect(finished)
  #expect(!finishedAgain)
  restored.start(at: morning.addingTimeInterval(700))
  #expect(restored.seconds(at: morning.addingTimeInterval(700)) == 60)
}

@Test
func focusCompletionCanStartExactlyOneConfiguredShortBreak() {
  let started = Date(timeIntervalSince1970: 20_000)
  let finished = started.addingTimeInterval(60)
  var timer = TimerState()
  timer.reset(mode: .focus, minutes: 1)
  timer.start(at: started)

  let focusFinished = timer.finishIfNeeded(at: finished, automaticBreakMinutes: 3)
  #expect(focusFinished)
  #expect(timer.mode == .shortBreak)
  #expect(timer.seconds(at: finished) == 180)
  #expect(timer.deadline == finished.addingTimeInterval(180))

  let duplicate = timer.finishIfNeeded(at: finished.addingTimeInterval(1), automaticBreakMinutes: 3)
  #expect(!duplicate)
  let breakEnd = finished.addingTimeInterval(180)
  let breakFinished = timer.finishIfNeeded(at: breakEnd, automaticBreakMinutes: 3)
  #expect(breakFinished)
  #expect(timer.seconds(at: breakEnd) == 0)
  #expect(timer.deadline == nil)
}

@Test @MainActor
func optInPreferencesRestoreMotionAndLastContentSection() throws {
  let suite = "app.arclet.navigation.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let original = Workspace(defaults: defaults)
  #expect(original.motionProfile == .balanced)
  #expect(!original.automaticallyStartBreak)

  original.select(.shelf)
  original.rememberSection = true
  original.motionProfile = .gentle
  original.automaticallyStartBreak = true

  let restored = Workspace(defaults: defaults)
  #expect(restored.tab == .shelf)
  #expect(restored.motionProfile == .gentle)
  #expect(restored.automaticallyStartBreak)
  restored.select(.focus)
  #expect(Workspace(defaults: defaults).tab == .focus)
  restored.rememberSection = false
  #expect(Workspace(defaults: defaults).tab == .home)
}

@Test @MainActor
func motionFrictionAndBrowserDetectionPreferencesPersist() throws {
  let suite = "app.arclet.motion.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }

  let workspace = Workspace(defaults: defaults)
  #expect(workspace.motionFriction == .balanced)
  #expect(workspace.media.autoDetectBrowsers)

  workspace.motionProfile = .fluid
  workspace.motionFriction = .viscous
  workspace.media.autoDetectBrowsers = false

  let restored = Workspace(defaults: defaults)
  #expect(restored.motionProfile == .fluid)
  #expect(restored.motionFriction == .viscous)
  #expect(!restored.media.autoDetectBrowsers)
}

@Test @MainActor
func upcomingCalendarEventStarts60SecondCountdownAndClearsOnStart() throws {
  let suite = "app.arclet.calendar-countdown.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }

  let base = Calendar.current.startOfDay(for: Date()).addingTimeInterval(36_000)
  let allDay = AgendaEvent(
    id: "all-day", title: "Holiday", calendar: "Personal",
    start: base, end: base.addingTimeInterval(86_400), allDay: true, join: nil)
  let meeting = AgendaEvent(
    id: "standup", title: "Daily Standup", calendar: "Work",
    start: base.addingTimeInterval(120), end: base.addingTimeInterval(1_920), allDay: false,
    join: URL(string: "https://meet.google.com/abc-defg-hij"))

  #expect(
    AgendaController.upcomingCountdown(
      in: [allDay, meeting], at: meeting.start.addingTimeInterval(-61)) == nil)
  #expect(
    AgendaController.upcomingCountdown(in: [allDay], at: base.addingTimeInterval(-30)) == nil)

  let atSixty = try #require(
    AgendaController.upcomingCountdown(
      in: [allDay, meeting], at: meeting.start.addingTimeInterval(-60)))
  #expect(atSixty.event == meeting)
  #expect(atSixty.secondsRemaining == 60)
  #expect(atSixty.compactLabel == "60s")

  let atSubSecond = try #require(
    AgendaController.upcomingCountdown(
      in: [allDay, meeting], at: meeting.start.addingTimeInterval(-0.4)))
  #expect(atSubSecond.secondsRemaining == 1)
  #expect(atSubSecond.compactLabel == "1s")

  #expect(AgendaController.upcomingCountdown(in: [allDay, meeting], at: meeting.start) == nil)

  let workspace = Workspace(defaults: defaults)
  #expect(workspace.showEventCountdown)
  workspace.agenda.todayEvents = [meeting]
  workspace.tick(at: meeting.start.addingTimeInterval(-51.5))
  #expect(workspace.upcomingEventCountdown?.compactLabel == "52s")
  #expect(Workspace.clockText(52) == "00:52")

  workspace.tick(at: meeting.start)
  #expect(workspace.upcomingEventCountdown == nil)

  workspace.showEventCountdown = false
  workspace.tick(at: meeting.start.addingTimeInterval(-30))
  #expect(workspace.upcomingEventCountdown == nil)
  #expect(!Workspace(defaults: defaults).showEventCountdown)
}

@Test @MainActor
func pickedColorFormattingStopwatchAndClipboardPinningWork() throws {
  let picked = PickedColor(red: 1.0, green: 0.5, blue: 0.0)
  #expect(picked.hex == "#FF8000")
  #expect(picked.rgbString == "rgb(255, 128, 0)")
  #expect(picked.hslString == "hsl(30, 100%, 50%)")
  #expect(picked.swiftUILiteral == "Color(red: 1.000, green: 0.500, blue: 0.000)")

  let start = Date(timeIntervalSince1970: 5_000)
  var stopwatch = StopwatchState()
  stopwatch.start(at: start)
  #expect(stopwatch.running)
  #expect(stopwatch.elapsed(at: start.addingTimeInterval(12.5)) == 12.5)
  stopwatch.recordLap(at: start.addingTimeInterval(12.5))
  stopwatch.pause(at: start.addingTimeInterval(20))
  #expect(!stopwatch.running)
  #expect(stopwatch.elapsed(at: start.addingTimeInterval(100)) == 20)
  #expect(stopwatch.laps == [12.5])
  stopwatch.reset()
  #expect(stopwatch.elapsed(at: start) == 0 && stopwatch.laps.isEmpty)

  let suite = "app.arclet.tools.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }

  let workspace = Workspace(defaults: defaults)
  workspace.recordPickedColor(picked)
  #expect(Workspace(defaults: defaults).pickedColors.map(\.hex) == ["#FF8000"])

  workspace.clipboard = [
    ClipboardItem(
      text: "https://example.com", date: start,
      linkURL: ClipboardItem.detectURL(in: "https://example.com")),
    ClipboardItem(text: "#FF8000", date: start, hexColor: BackdropRGB(hex: "#FF8000")),
  ]
  #expect(workspace.clipboard[0].linkURL?.absoluteString == "https://example.com")
  #expect(ClipboardItem.detectURL(in: "not a url") == nil)
  workspace.togglePinClipboard(workspace.clipboard[1].id)
  #expect(workspace.clipboard.first?.text == "#FF8000")
  workspace.clearUnpinnedClipboard()
  #expect(workspace.clipboard.map(\.text) == ["#FF8000"])
}

@Test @MainActor
func powerTransitionsDetectChargerConnectAndDisconnectCleanly() throws {
  let onBattery = BatteryStatus(
    percent: 64, charging: false, onACPower: false, timeRemainingMinutes: 185)
  let acConnected = BatteryStatus(
    percent: 64, charging: false, onACPower: true, timeRemainingMinutes: nil)
  let charging = BatteryStatus(
    percent: 65, charging: true, onACPower: true, timeRemainingMinutes: 42)

  #expect(!onBattery.pluggedIn)
  #expect(acConnected.pluggedIn)
  #expect(charging.pluggedIn)
  #expect(acConnected.symbol == "battery.100.bolt")
  #expect(onBattery.symbol == "battery.75")

  #expect(PowerTransition.detect(from: nil, to: charging) == nil)
  #expect(PowerTransition.detect(from: onBattery, to: acConnected) == .connected)
  #expect(PowerTransition.detect(from: acConnected, to: charging) == nil)
  #expect(PowerTransition.detect(from: charging, to: onBattery) == .disconnected)

  let suite = "app.arclet.power.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.battery = charging
  workspace.powerHUD = PowerHUDState(connected: true, percent: 65, timeRemainingMinutes: 42)

  let layout = PanelLayout()
  let geometry = NotchGeometry(
    screen: CGRect(x: 0, y: 0, width: 1_510, height: 982),
    left: CGRect(x: 0, y: 945, width: 650, height: 37),
    right: CGRect(x: 860, y: 945, width: 650, height: 37), safeTop: 37)
  layout.update(geometry, density: .standard)

  let view = OverlayView(
    workspace: workspace, layout: layout, chipAction: {}, close: {}
  )
  .frame(width: layout.compactWidth + 68, height: layout.compactHeight)
  let renderer = ImageRenderer(
    content: view.environment(\.notchWindowGlassEnabled, false).environment(\.notchSnapshot, true))
  renderer.scale = 2
  let image = try #require(renderer.cgImage)
  #expect(image.width == Int((layout.compactWidth + 68) * 2))
}

@Test @MainActor
func prompterWordTrackerAdvancesWordByWordAndScriptsPersist() throws {
  let sample = "Hi! This turns the notch into your workspace."
  let tokens = PrompterWordTracker.tokens(for: sample)
  #expect(
    tokens.map(\.normalized) == [
      "hi", "this", "turns", "the", "notch", "into", "your", "workspace",
    ])
  let lines = PrompterWordTracker.lines(from: tokens, maxCharacters: 20)
  #expect(lines.count >= 2)
  #expect(PrompterWordTracker.lineID(forWord: 0, in: lines) == 0)

  let nextAfterTwo = PrompterWordTracker.advanceWordIndex(
    transcript: "hi this", tokens: tokens, from: 0)
  #expect(nextAfterTwo == 2)
  #expect(tokens[2].text == "turns")

  let nextAfterOne = PrompterWordTracker.advanceWordIndex(
    transcript: "hi this turns", tokens: tokens, from: 2)
  #expect(nextAfterOne == 3)

  let suite = "app.arclet.prompter.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }

  let workspace = Workspace(defaults: defaults)
  #expect(workspace.prompterScripts.count == 1)
  workspace.addPrompterScript(title: "Demo Pitch", body: sample)
  #expect(workspace.prompterScripts.count == 2)
  #expect(workspace.currentPrompterScript.title == "Demo Pitch")
  workspace.prompterMode = .scroll
  workspace.prompterFontStep = 3

  let restored = Workspace(defaults: defaults)
  #expect(restored.currentPrompterScript.title == "Demo Pitch")
  #expect(restored.script == sample)
  #expect(restored.prompterMode == .scroll)
  #expect(restored.prompterFontStep == 3)

  restored.renameCurrentPrompterScript("Keynote")
  #expect(restored.currentPrompterScript.title == "Keynote")
  restored.deleteCurrentPrompterScript()
  #expect(restored.prompterScripts.count == 1)

  restored.select(.tools, tool: .prompter)
  restored.expanded = true
  let view = PrompterPage(workspace: restored, accent: .white).frame(width: 560, height: 240)
  let renderer = ImageRenderer(content: view.environment(\.notchSnapshot, true))
  renderer.scale = 2
  #expect(renderer.cgImage != nil)
}

@Test
func timedLyricsHandleOffsetsMultipleTimestampsAndInvalidRows() {
  let lyrics = Lyrics.parse(
    """
    [ti:Arc]
    [offset:-250]
    [00:03.5][00:05.75]Second line
    [00:00.1]First line
    [00:61.1]Invalid time
    [00:32.1]
    """)
  #expect(lyrics.map(\.text) == ["First line", "Second line", "Second line"])
  #expect(lyrics.map(\.time) == [0, 3.25, 5.5])
}

@Test
func meetingLinksRequireHTTPSAndKnownHosts() {
  let output = MeetingLink.find(in: [
    "https://zoom.us.example.com/fake",
    "http://zoom.us/fake",
    "Here's the call (https://app.webex.com/meet/arc).",
  ])
  #expect(output?.absoluteString == "https://app.webex.com/meet/arc")
  #expect(MeetingLink.find(in: ["http://zoom.us/fake", "https://fakezoom.us/x"]) == nil)
}

@Test
func voiceMatchingAdvancesWithTheEndOfTheLine() {
  let lines = ["Welcome to the test.", "Here is how the work goes.", "Thank you for listening."]
  #expect(PrompterText.follow(transcript: "welcome to the test", lines: lines, from: 0) == 1)
  #expect(PrompterText.follow(transcript: "here is how", lines: lines, from: 0) == 1)
  #expect(
    PrompterText.follow(transcript: "completely unrelated phrase", lines: lines, from: 1) == nil)
  #expect(PrompterText.follow(transcript: "thank you for listening", lines: lines, from: 2) == nil)
}

@Test @MainActor
func workspacePersistsNotesTasksAndShelfWithoutMovingOriginalFiles() throws {
  let name = "app.arclet.test.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: name))
  defer { defaults.removePersistentDomain(forName: name) }
  let original = Workspace(defaults: defaults)
  original.notes = "Review the draft"
  original.accent = .frost
  original.addTask("   ")
  original.addTask("  Send revisions   ")
  let task = try #require(original.tasks.first)
  original.setTaskCompletion(task.id, done: true)

  let dir = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: dir) }
  let file = dir.appendingPathComponent("draft.txt")
  try Data("Hello".utf8).write(to: file)
  original.addFiles([file, file, dir.appendingPathComponent("missing.txt")])
  #expect(original.files.count == 1)

  let restored = Workspace(defaults: defaults)
  #expect(restored.notes == "Review the draft")
  #expect(restored.accent == .frost)
  #expect(restored.tasks.map(\.title) == ["Send revisions"])
  #expect(restored.tasks.map(\.done) == [true])
  let storedFile = try #require(restored.files.first)
  #expect(storedFile.url.resolvingSymlinksInPath() == file.resolvingSymlinksInPath())
  restored.removeFile(storedFile.id)
  #expect(FileManager.default.fileExists(atPath: file.path))
}

@Test
func textAndPDFRoundTripThroughAReplacementDestination() async throws {
  let dir = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: dir) }
  let source = dir.appendingPathComponent("notes.txt")
  let pdf = dir.appendingPathComponent("notes.pdf")
  let extracted = dir.appendingPathComponent("extracted.txt")
  let text =
    "Arclet conversion test\n\n" + String(repeating: "Readable text keeps its place.\n", count: 130)
  try text.write(to: source, atomically: true, encoding: .utf8)
  try Data("replace me".utf8).write(to: pdf)
  try await FileConversion.convert(source, to: pdf, format: .pdf)
  let document = try #require(PDFDocument(url: pdf))
  #expect(document.pageCount > 1)
  try await FileConversion.convert(pdf, to: extracted, format: .text)
  let result = try String(contentsOf: extracted, encoding: .utf8)
  #expect(result.contains("Arclet conversion test"))
  #expect(result.components(separatedBy: "Readable text keeps its place.").count == 131)
  #expect(try String(contentsOf: source, encoding: .utf8) == text)
  #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).count == 3)
}

@Test
func conversionRejectsTheSourcePathAndUnsupportedFormats() async throws {
  let dir = try temporaryFolder()
  defer { try? FileManager.default.removeItem(at: dir) }
  let source = dir.appendingPathComponent("notes.txt")
  let alias = dir.appendingPathComponent("alias.txt")
  try Data("original".utf8).write(to: source)
  try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: source)
  await #expect(throws: FileConversion.Error.sameFile) {
    try await FileConversion.convert(source, to: alias, format: .pdf)
  }
  await #expect(throws: FileConversion.Error.unsupported) {
    try await FileConversion.convert(
      source, to: dir.appendingPathComponent("notes.mp4"), format: .mp4)
  }
  #expect(try String(contentsOf: source, encoding: .utf8) == "original")
}

@Test @MainActor
func panelCanRenderEveryPageInBothDensities() throws {
  let defaults = try #require(UserDefaults(suiteName: "app.arclet.render.\(UUID())"))
  let workspace = Workspace(defaults: defaults)
  let panel = PanelLayout()
  workspace.expanded = true
  let geometry = NotchGeometry(
    screen: CGRect(x: 0, y: 0, width: 1_510, height: 982),
    left: CGRect(x: 0, y: 945, width: 650, height: 37),
    right: CGRect(x: 860, y: 945, width: 650, height: 37), safeTop: 37
  )
  let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"].map {
    URL(fileURLWithPath: $0, isDirectory: true)
  }

  for density in PanelDensity.allCases {
    workspace.density = density
    panel.update(geometry, density: density)
    #expect(panel.contentHeight == (density == .standard ? 195 : 255))
    for tab in WorkspaceTab.allCases {
      workspace.select(tab)
      let view = OverlayView(
        workspace: workspace, layout: panel, chipAction: {}, close: {}
      )
      .frame(width: panel.width, height: panel.height)
      let renderer = ImageRenderer(
        content:
          view
          .environment(\.notchWindowGlassEnabled, false)
          .environment(\.notchSnapshot, true)
      )
      renderer.scale = 2
      let image = try #require(renderer.cgImage)
      #expect(image.width == Int(panel.width * 2))
      #expect(image.height == Int(panel.height * 2))
      let rep = NSBitmapImageRep(cgImage: image)
      let upperCenter = try #require(rep.colorAt(x: image.width / 2, y: 6)?.usingColorSpace(.sRGB))
      #expect(upperCenter.alphaComponent > 0.99)
      #expect(upperCenter.redComponent < 0.01)
      #expect(upperCenter.greenComponent < 0.01)
      #expect(upperCenter.blueComponent < 0.01)
      if let directory {
        let url = directory.appendingPathComponent("\(density.rawValue)-\(tab.rawValue).png")
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
      }
    }
  }
}

@Test @MainActor
func homeMusicCardRendersTheSameMetadataDuringPlaybackAndSeeking() async throws {
  let suite = "app.arclet.home-playback-render.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let date = Date()
  let track = Track(
    title: "A Long Way Through the City", artist: "The Studio Ensemble", album: "Live Sessions",
    player: .music, playing: false, position: 14, duration: 210, artworkReference: "",
    sampledAt: date
  )
  let layout = PanelLayout()
  for density in PanelDensity.allCases {
    workspace.density = density
    layout.height = density.height
    workspace.media.track = track

    func render() throws -> (image: CGImage, pixels: Data) {
      let content = HomePage(workspace: workspace, accent: .cyan)
        .frame(width: density.width - 48, height: layout.contentHeight)
        .foregroundStyle(Ink.text)
        .environment(\.notchWindowGlassEnabled, false)
        .environment(\.notchSnapshot, true)
      let image = try #require(ImageRenderer(content: content).cgImage)
      let rowBytes = image.width * 4
      let context = try #require(
        CGContext(
          data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
          bytesPerRow: rowBytes, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      let data = try #require(context.data)
      return (image, Data(bytes: data, count: rowBytes * image.height))
    }

    let lyrics = workspace.media.lyricController
    lyrics.setAutomatic(false)
    lyrics.select(nil)
    let idle = try render()
    let loaded = lyrics.select(track) { "[00:30.00]A lyric for the active playback position" }
    await loaded?.value
    guard case .synced = lyrics.state else {
      Issue.record("Expected a synced lyric during the Home render")
      return
    }
    workspace.media.track = track.seeking(to: 38, at: date).settingPlayback(true, at: date)
    let playing = try render()
    #expect(playing.image.width == idle.image.width && playing.image.height == idle.image.height)
    let largestChannelDelta = zip(playing.pixels, idle.pixels).lazy.map { abs(Int($0) - Int($1)) }
      .max()
    #expect(largestChannelDelta.map { $0 <= 2 } == true)
    if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
      let url = URL(fileURLWithPath: directory).appendingPathComponent(
        "\(density.rawValue)-home-track.png")
      let png = try #require(
        NSBitmapImageRep(cgImage: playing.image).representation(using: .png, properties: [:]))
      try png.write(to: url)
    }
  }
}

@Test @MainActor
func mediaRendersLongTimestampedLyricsInBothDensities() async throws {
  let suite = "app.arclet.lyric-render.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let track = Track(
    title: "Windows in the Rain", artist: "Studio A", album: "Sessions", player: .music,
    playing: false, position: 52, duration: 185, artworkReference: "", sampledAt: Date())
  let lyrics = workspace.media.lyricController
  workspace.expanded = true
  workspace.tab = .media
  workspace.media.track = track
  lyrics.setAutomatic(false)
  let loaded = lyrics.select(track) {
    """
    [00:40.00]Where all the side streets meet
    [00:48.00]<00:48.00>Somewhere <00:50.00>between <00:51.00>the city lights and the morning rain
    [00:58.00]Every open window has a story
    [01:04.00]Along the edge of the sky
    """
  }
  await loaded?.value
  guard case .synced(let lines, .player) = lyrics.state else {
    Issue.record("Expected timestamped Apple Music lyrics for the media panel")
    return
  }
  #expect(Lyrics.activeIndex(in: lines, at: track.position) == 1)

  let layout = PanelLayout()
  let geometry = NotchGeometry(
    screen: CGRect(x: 0, y: 0, width: 1_510, height: 982),
    left: CGRect(x: 0, y: 945, width: 650, height: 37),
    right: CGRect(x: 860, y: 945, width: 650, height: 37), safeTop: 37)
  for density in PanelDensity.allCases {
    workspace.density = density
    layout.update(geometry, density: density)

    let compact = layout.expandedSize(for: .media, media: .player)
    let split = layout.expandedSize(for: .media, media: .split)
    #expect(compact.width < split.width)
    #expect(layout.expandedSize(for: .media, media: .focused) == split)
    for tab in WorkspaceTab.allCases {
      for mode in MediaPresentation.allCases {
        #expect(layout.expandedSize(for: tab, media: mode).height == density.height)
      }
    }

    for mode in MediaPresentation.allCases {
      workspace.mediaPresentation = mode
      let size = layout.expandedSize(for: .media, media: mode)
      let content = OverlayView(
        workspace: workspace, layout: layout, chipAction: {}, close: {}
      )
      .environment(\.notchWindowGlassEnabled, false)
      .environment(\.notchSnapshot, true)
      let bitmap = try await renderNotchWidget(content, size: size)
      #expect(bitmap.size == size)

      if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
        let url = URL(fileURLWithPath: directory).appendingPathComponent(
          "\(density.rawValue)-media-\(mode).png")
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: url)
      }
    }
  }
  workspace.select(.home)
  #expect(workspace.mediaPresentation == .player)
  #expect(MediaPresentation.focused.previous == .split)
  #expect(MediaPresentation.split.previous == .player)
}

private func temporaryFolder() throws -> URL {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
    "arclet-test-\(UUID())")
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  return directory
}
