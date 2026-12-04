import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func liquidSliderClampsScrubsAndKeepsTheExactEndpoints() {
  let timeline = SliderScale(range: 0...213)
  #expect(timeline.value(at: -1) == 0)
  #expect(timeline.value(at: 1.2) == 213)
  #expect(timeline.value(at: 0.5) == 106.5)
  #expect(timeline.normalized(106.5) == 0.5)
  let alignment = SliderScale(range: -80...80, step: 1)
  #expect(alignment.quantized(14.7) == 15)
  #expect(alignment.quantized(-100) == -80)
  #expect(alignment.normalized(80) == 1)
  #expect(SliderScale(range: 10...49, step: 7).value(at: 1) == 49)
}

@Test
func localPlaybackSeekIsImmediatelyReflectedAndDurationClamped() {
  let start = Date(timeIntervalSince1970: 50)
  let track = Track(
    title: "Test", artist: "Artist", album: "", player: .music, playing: true,
    position: 7, duration: 95, artworkReference: "", sampledAt: start)
  let seek = track.seeking(to: 72, at: start.advanced(by: 2))
  #expect(seek.signature == track.signature)
  #expect(seek.elapsed(at: start.advanced(by: 2)) == 72)
  #expect(seek.elapsed(at: start.advanced(by: 7)) == 77)
  #expect(track.seeking(to: 112, at: start).position == 95)
  #expect(track.seeking(to: -2, at: start).position == 0)
  #expect(track.seeking(to: .nan, at: start).position == 7)
}

@Test @MainActor
func backgroundDefaultsToLiquidGlassSyncedWithSystemAndPersistsSelectedStyles() throws {
  let suite = "arclet-background-color-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("Coastal", forKey: "glassFinish")
  let preferences = BackdropPreferences(defaults: defaults, systemIsDark: true)

  #expect(preferences.style == .liquid)
  #expect(preferences.appearance == .dark)
  preferences.syncSystemAppearance(false)
  #expect(preferences.appearance == .light)
  preferences.syncSystemAppearance(true)
  #expect(preferences.appearance == .dark)

  preferences.style = .coast
  #expect(preferences.appearance == .light)
  preferences.color = BackdropRGB(red: 0.1, green: 0.13, blue: 0.16)
  preferences.style = .color

  let restored = BackdropPreferences(defaults: defaults, systemIsDark: false)
  #expect(restored.style == .color)
  #expect(restored.color == preferences.color)
  #expect(restored.appearance == .dark)
  restored.color = BackdropRGB(red: 1, green: 0.9, blue: 0.8)
  #expect(restored.appearance == .light)
  restored.style = .black
  #expect(BackdropPreferences(defaults: defaults).style == .black)
  restored.style = .liquid
  #expect(BackdropPreferences(defaults: defaults, systemIsDark: false).appearance == .light)
}

@Test @MainActor
func liquidGlassOpticalParametersAdaptToThemeFinishAndProgress() throws {
  if LiquidGlassShaderLibrary.device != nil {
    #expect(LiquidGlassShaderLibrary.isReady)
  }
  let frostedLight = LiquidGlassParameters(
    width: 720, height: 320, hardware: true, progress: 1, isDark: false, finish: .frosted)
  let smokedDark = LiquidGlassParameters(
    width: 720, height: 320, hardware: true, progress: 1, isDark: true, finish: .smoked)
  let compact = LiquidGlassParameters(
    width: 240, height: 37, hardware: true, progress: 0, isDark: true, finish: .frosted)

  #expect(frostedLight.chromaticDispersion > smokedDark.chromaticDispersion)
  #expect(frostedLight.refractionStrength > smokedDark.refractionStrength)
  #expect(frostedLight.specularPower > smokedDark.specularPower)
  #expect(frostedLight.tintAlpha < smokedDark.tintAlpha)
  #expect(frostedLight.fresnelIntensity > smokedDark.fresnelIntensity)
  #expect(frostedLight.cornerRadius > compact.cornerRadius)
  #expect(frostedLight.topInset > compact.topInset)

  let suite = "arclet-liquid-render-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.expanded = true
  let layout = PanelLayout()
  let geometry = NotchGeometry(
    screen: CGRect(x: 0, y: 0, width: 1_510, height: 982),
    left: CGRect(x: 0, y: 945, width: 650, height: 37),
    right: CGRect(x: 860, y: 945, width: 650, height: 37), safeTop: 37)
  layout.update(geometry, density: .standard)

  for isDark in [true, false] {
    workspace.background.syncSystemAppearance(isDark)
    #expect(workspace.background.appearance == (isDark ? .dark : .light))
    let view = OverlayView(
      workspace: workspace, layout: layout, chipAction: {}, close: {}, pin: {}
    )
    .frame(width: layout.width, height: layout.height)
    let renderer = ImageRenderer(
      content:
        view
        .environment(\.notchWindowGlassEnabled, false)
        .environment(\.notchSnapshot, true))
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    #expect(image.width == Int(layout.width * 2))
  }
}

@Test @MainActor
func backgroundPhotoImportIsPersistentAndARejectedImagePreservesThePreviousPhoto() async throws {
  let suite = "arclet-background-photo-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
    suite, isDirectory: true)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let source = project.appendingPathComponent("Resources/Coastal.jpg")
  let preferences = BackdropPreferences(defaults: defaults, directory: directory)

  try await preferences.importPhoto(from: source)
  #expect(preferences.style == .photo)
  #expect(preferences.photo != nil)

  let imported = directory.appendingPathComponent("Background.jpg")
  let original = try Data(contentsOf: imported)
  let invalid = directory.appendingPathComponent("invalid.png")
  try Data("Invalid image".utf8).write(to: invalid)
  await #expect(throws: BackdropImage.ImportError.decode) {
    try await preferences.importPhoto(from: invalid)
  }
  #expect(try Data(contentsOf: imported) == original)

  let restored = BackdropPreferences(defaults: defaults, directory: directory)
  #expect(restored.style == .photo)
  #expect(restored.photo != nil)
  #expect(restored.appearance == preferences.appearance)
  try FileManager.default.removeItem(at: imported)
  #expect(BackdropPreferences(defaults: defaults, directory: directory).style == .liquid)
}

@Test @MainActor
func dropsOnlyAffectTheirSelectedDestination() throws {
  let suite = "arclet-drop-tests-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
    "arclet-drop-\(UUID())")
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let content = directory.appendingPathComponent("readme.txt")
  try Data("Conversion fixture".utf8).write(to: content)

  workspace.receiveFiles([content], at: .convert)
  #expect(workspace.converter.source == content)
  #expect(workspace.files.isEmpty)
  workspace.receiveFiles([directory], at: .store)
  #expect(workspace.files.count == 1)
  #expect(workspace.converter.source == content)
  workspace.receiveFiles([directory], at: .convert)
  #expect(workspace.converter.source == content)
  #expect(workspace.files.count == 1)
  #expect(workspace.notification?.contains("cannot be converted") == true)
  workspace.receiveFiles([content, content], at: .convert)
  #expect(workspace.notification == "Drop one file at a time to convert it.")
}

@Test @MainActor
func fileDropReadsARealNativeFileProvider() async throws {
  let input = URL(fileURLWithPath: "/tmp/arclet-file-provider-fixture.txt")
  let provider = NSItemProvider(object: input as NSURL)
  let urls = await withCheckedContinuation { continuation in
    let accepted = FileDrop.accept([provider]) { urls in
      continuation.resume(returning: urls)
    }
    if !accepted { continuation.resume(returning: []) }
  }
  #expect(urls == [input])
}

@Test
func backgroundHexColorsAcceptOnlySixHexDigits() throws {
  let color = try #require(BackdropRGB(hex: "  #1a2B3C "))
  #expect(color.hex == "#1A2B3C")
  #expect(BackdropRGB(hex: "FFFFFF")?.hex == "#FFFFFF")
  #expect(BackdropRGB(hex: "+00000") == nil)
  #expect(BackdropRGB(hex: "#123") == nil)
  #expect(BackdropRGB(hex: "#XX1122") == nil)
}

@Test
func timerRulerSnapsAndAdjustsAnActiveDeadlineWithoutPausing() {
  let date = Date(timeIntervalSince1970: 80)
  var timer = TimerState()
  timer.reset(mode: .shortBreak, minutes: 5)
  timer.start(at: date)
  let now = date.addingTimeInterval(20)
  let seconds = TimerAdjustment.seconds(from: timer.seconds(at: now), by: 16)
  #expect(seconds == 310)
  timer.adjust(remaining: seconds, at: now)
  #expect(timer.deadline == now.addingTimeInterval(310))
  #expect(timer.seconds(at: now) == 310)
  #expect(timer.total == 310)
  timer.pause(at: now)
  timer.adjust(remaining: 0, at: now)
  #expect(timer.deadline == nil)
  #expect(timer.remaining == 1)
  #expect(TimerAdjustment.seconds(from: 10_790, by: 120) == 10_800)
}

@Test
func timerScrubSignalsOnlyChangedStepsInEitherDirection() {
  var scrub = TimerScrub(seconds: 60)
  let reportedChanges = [2, 8, 10, -8, 0].map { scrub.update(translation: CGFloat($0)) }
  #expect(reportedChanges == [false, true, false, true, true])
  #expect(scrub.seconds == scrub.initialSeconds)

  var completed = TimerScrub(seconds: 0)
  let completedChanges = [-30, 8].map { completed.update(translation: CGFloat($0)) }
  #expect(completedChanges == [false, true])
  #expect(completed.seconds == 15)

  var maximum = TimerScrub(seconds: TimerState.adjustmentRange.upperBound)
  let maximumChanges = [20, -8].map { maximum.update(translation: CGFloat($0)) }
  #expect(maximumChanges == [false, true])
  #expect(maximum.seconds == 10_785)
}

@Test
func timerRulerTracksThePointerAndBoundsFlingMomentum() {
  var scrub = TimerScrub(seconds: 120)
  let changed = scrub.update(translation: 2)
  #expect(!changed)
  #expect(scrub.rulerSeconds == 123.75 && scrub.seconds == 120)
  let forward = TimerAdjustment.releaseTranslation(8, predicted: 4_000)
  let backward = TimerAdjustment.releaseTranslation(-8, predicted: -4_000)
  #expect(forward == 56 && backward == -56)
  #expect(TimerAdjustment.releaseTranslation(8, predicted: 8) == 8)
  #expect(TimerAdjustment.seconds(from: 10_790, by: forward) == 10_800)
  #expect(TimerAdjustment.seconds(from: 15, by: backward) == 1)

  var session = TimerScrollSession()
  let dxTranslation = session.advance(deltaX: -12, deltaY: 1, precise: true)
  #expect(dxTranslation > 13)
  var wheelScrub = TimerScrub(seconds: 120)
  let wheelChanged = wheelScrub.update(translation: dxTranslation)
  #expect(wheelChanged)
  #expect(wheelScrub.seconds == 150)

  let dyTranslation = session.advance(deltaX: 0, deltaY: -20, precise: true)
  #expect(dyTranslation < dxTranslation)
  let nanAdvance = session.advance(deltaX: .nan, deltaY: 5, precise: true)
  #expect(nanAdvance == dyTranslation)
  session.reset()
  #expect(session.translation == 0)
  let discreteAdvance = session.advance(deltaX: -1, deltaY: 0, precise: false)
  #expect(discreteAdvance == 8)
}

@Test
func playbackMeterRespondsToAudioAndIgnoresInvalidSamples() {
  let silent: [Float] = [0, .nan, 0, .infinity]
  let music: [Float] = [0.3, -0.2, 0.5, -0.2]
  let quietLevels = silent.withUnsafeBufferPointer(PlaybackLevels.measure)
  let musicLevels = music.withUnsafeBufferPointer(PlaybackLevels.measure)
  #expect(quietLevels.loudness == 0 && quietLevels.peak == 0)
  #expect(musicLevels.loudness > 0.8 && musicLevels.loudness <= 1)
  #expect(musicLevels.peak == 0.625)
}

@Test
func albumThemeExtractsColorsFromRealArtwork() throws {
  let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let palette = try #require(
    AlbumTheme.sample(Data(contentsOf: project.appendingPathComponent("Resources/Coastal.jpg"))))
  #expect(palette.primary != palette.secondary)
  #expect(AlbumTheme.sample(Data([0, 1, 2, 3])) == nil)
}

@Test
func browserMediaParsingExtractsYouTubeTrackThumbnailAndFavicon() throws {
  let watchURL = try #require(URL(string: "https://www.youtube.com/watch?v=dQw4w9WgXcQ"))
  let track = try #require(
    BrowserMediaSite.buildTrack(
      rawTitle: "(2) Never Gonna Give You Up - YouTube",
      url: watchURL,
      player: .chrome,
      jsMetadata: nil,
      audioActive: true,
      windowIndex: 1,
      tabIndex: 2
    ))
  #expect(track.title == "Never Gonna Give You Up")
  #expect(track.artist == "YouTube")
  #expect(track.siteName == "YouTube")
  #expect(track.playing)
  #expect(track.artworkReference == "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
  #expect(track.faviconURL?.absoluteString == "https://www.youtube.com/favicon.ico")
  #expect(track.tabWindowIndex == 1 && track.tabIndex == 2)

  let idleSearchURL = try #require(URL(string: "https://www.youtube.com/results?search_query=lofi"))
  #expect(
    BrowserMediaSite.buildTrack(
      rawTitle: "lofi - YouTube", url: idleSearchURL, player: .chrome,
      jsMetadata: nil, audioActive: false, windowIndex: 1, tabIndex: 1) == nil)

  let radioURL = try #require(URL(string: "https://radio.example.org/live"))
  let activeCustom = try #require(
    BrowserMediaSite.buildTrack(
      rawTitle: "Night Stream", url: radioURL, player: .safari,
      jsMetadata: nil, audioActive: true, windowIndex: 1, tabIndex: 1))
  #expect(activeCustom.siteName == "radio.example.org")
  #expect(activeCustom.faviconURL?.absoluteString == "https://radio.example.org/favicon.ico")
}

@Test
func browserJSMetadataParsesMediaSessionFieldsAndFavicon() throws {
  let payload = [
    "Midnight City",
    "M83",
    "Hurry Up, We're Dreaming",
    "1",
    "42.5",
    "243.0",
    "https://cdn.example.com/cover.jpg",
    "https://music.example.com/assets/icon.png",
  ].joined(separator: "\u{1f}")

  let parsed = try #require(BrowserJSMetadata.parse(payload))
  #expect(parsed.title == "Midnight City")
  #expect(parsed.artist == "M83")
  #expect(parsed.album == "Hurry Up, We're Dreaming")
  #expect(parsed.playing)
  #expect(parsed.position == 42.5)
  #expect(parsed.duration == 243.0)
  #expect(parsed.artworkURL?.absoluteString == "https://cdn.example.com/cover.jpg")
  #expect(parsed.faviconURL?.absoluteString == "https://music.example.com/assets/icon.png")
  #expect(BrowserJSMetadata.parse("") == nil)

  let pageURL = try #require(URL(string: "https://www.soundcloud.com/artist/track"))
  let faster = try #require(BrowserJSMetadata.parse(payload + "\u{1f}1.5"))
  let start = Date(timeIntervalSince1970: 50)
  let track = try #require(
    BrowserMediaSite.buildTrack(
      rawTitle: "Midnight City", url: pageURL, player: .safari,
      jsMetadata: faster, audioActive: true, windowIndex: 1, tabIndex: 1, now: start))
  #expect(track.elapsed(at: start.addingTimeInterval(2)) == 45.5)
  let seek = track.seeking(to: 8, at: start)
  #expect(seek.elapsed(at: start.addingTimeInterval(2)) == 11)
  #expect(BrowserJSMetadata.parse(payload + "\u{1f}")?.playbackRate == nil)

  let candidates = FaviconResolver.candidates(for: pageURL, explicit: parsed.faviconURL)
  #expect(candidates.first == parsed.faviconURL)
  #expect(candidates.contains(URL(string: "https://www.soundcloud.com/favicon.ico")!))
  #expect(candidates.contains(URL(string: "https://soundcloud.com/favicon.ico")!))
  #expect(candidates.last?.host == "www.google.com")
}

@Test
func sectionLensTracksBetweenTabsAndSnapsWithinTheDock() {
  #expect(SectionTrack.position(at: -20, cellWidth: 80, count: 8) == 0)
  #expect(SectionTrack.position(at: 120, cellWidth: 80, count: 8) == 1)
  #expect(SectionTrack.position(at: 170, cellWidth: 80, count: 8) == 1.625)
  #expect(SectionTrack.position(at: 1_000, cellWidth: 80, count: 8) == 7)
  #expect(SectionTrack.position(at: .nan, cellWidth: 80, count: 8) == 0)
  #expect(SectionTrack.position(at: 120, cellWidth: 0, count: 0) == 0)
}

@Test
func stopConfirmationRequiresStartingOnTheThumbAndReleasingNearTheEnd() {
  let width: CGFloat = 26
  let travel: CGFloat = 96
  #expect(SlideConfirmation.progress(-20, travel: travel) == 0)
  #expect(SlideConfirmation.progress(48, travel: travel) == 0.5)
  #expect(SlideConfirmation.progress(140, travel: travel) == 1)
  #expect(SlideConfirmation.progress(.infinity, travel: travel) == 0)
  #expect(
    !SlideConfirmation.shouldConfirm(start: 8, thumbWidth: width, translation: 0, travel: travel))
  #expect(
    !SlideConfirmation.shouldConfirm(start: 8, thumbWidth: width, translation: 86, travel: travel))
  #expect(
    !SlideConfirmation.shouldConfirm(start: 35, thumbWidth: width, translation: 96, travel: travel))
  #expect(
    !SlideConfirmation.shouldConfirm(start: -1, thumbWidth: width, translation: 96, travel: travel))
  #expect(!SlideConfirmation.shouldConfirm(start: 8, thumbWidth: width, translation: 96, travel: 0))
  #expect(
    SlideConfirmation.shouldConfirm(start: 8, thumbWidth: width, translation: 87, travel: travel))
}

@Test @MainActor
func glassControlsRenderConfirmedPendingAndCheckedStates() throws {
  for scheme in [ColorScheme.light, .dark] {
    let view = VStack(spacing: 12) {
      SectionBar(selected: .focus, accent: .cyan, select: { _ in })
      HStack(spacing: 10) {
        ActionButton(title: "Connect", icon: "link", tint: .cyan, action: {})
        ActionButton(
          title: "Connect", icon: "link", tint: .cyan, pendingTitle: "Connecting…", action: {})
        ActionButton(title: "Reset", icon: "arrow.counterclockwise", action: {})
        SlideToConfirm(tint: .cyan, confirmed: false, confirm: {}).frame(width: 126)
        SlideToConfirm(tint: .cyan, confirmed: true, confirm: {}).frame(width: 126)
      }
      VStack(spacing: 4) {
        Toggle("Check audio sources", isOn: .constant(false))
        Toggle("Set up focus timer", isOn: .constant(true))
      }
      .toggleStyle(GlassChecklistStyle(tint: .cyan))
    }
    .foregroundStyle(Ink.text)
    .padding(16)
    .frame(width: 650)
    .background(Ink.popover)
    .environment(\.colorScheme, scheme)
    .environment(\.notchWindowGlassEnabled, false)
    .environment(\.notchSnapshot, true)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    #expect(image.width == 1_300)
    #expect(image.height == 332)

    if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
      let png = try #require(
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
      try png.write(
        to: URL(fileURLWithPath: directory).appendingPathComponent("controls-\(scheme).png"))
    }
  }
}

@Test @MainActor
func settingChecklistCompletionIsIdempotentAndIgnoresARemovedTask() throws {
  let suite = "arclet-checklist-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.addTask("Check glass controls")
  let item = try #require(workspace.tasks.first)
  workspace.setTaskCompletion(item.id, done: true)
  workspace.setTaskCompletion(item.id, done: true)
  #expect(workspace.tasks.first?.done == true)
  workspace.setTaskCompletion(item.id, done: false)
  #expect(workspace.tasks.first?.done == false)
  workspace.removeTask(item.id)
  workspace.setTaskCompletion(item.id, done: true)
  #expect(workspace.tasks.isEmpty)
}

@Test
func sliderPreviewsStayContinuousAndOnlyPublishAtThePreviewCadence() {
  let scale = SliderScale(range: 0...1, step: 0.02)
  #expect(scale.continuousValue(at: 0.517) == 0.517)
  #expect(scale.value(at: 0.517) == 0.52)
  var drag = SliderDrag(value: 0)
  var previews: [Double] = []
  let start = Date(timeIntervalSinceReferenceDate: 50)
  for tick in 0...120 {
    drag.value = scale.continuousValue(at: Double(tick) / 120)
    if drag.takePreview(at: start.addingTimeInterval(Double(tick) / 120)) {
      previews.append(drag.value)
    }
  }
  #expect(previews.count <= 16)
  #expect(previews.count > 10)
  #expect(previews.first == 0)
  #expect(drag.value == 1)
  #expect(scale.quantized(drag.value) == 1)

  #expect(SliderDrag.rubberBandFraction(0.5) == 0.5)
  #expect(SliderDrag.rubberBandFraction(-0.4) < 0 && SliderDrag.rubberBandFraction(-0.4) > -0.029)
  #expect(SliderDrag.rubberBandFraction(1.4) > 1 && SliderDrag.rubberBandFraction(1.4) < 1.029)
  #expect(SliderDrag.rubberBandFraction(.nan) == 0)
}
