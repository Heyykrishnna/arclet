import AppKit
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
func backgroundDefaultsToBlackAndPersistsTheSelectedColor() throws {
  let suite = "arclet-background-color-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("Coastal", forKey: "glassFinish")
  let preferences = Workspace(defaults: defaults).background

  #expect(preferences.style == .black)
  #expect(preferences.appearance == .dark)
  preferences.style = .coast
  #expect(preferences.appearance == .light)
  preferences.color = BackdropRGB(red: 0.1, green: 0.13, blue: 0.16)
  preferences.style = .color

  let restored = BackdropPreferences(defaults: defaults)
  #expect(restored.style == .color)
  #expect(restored.color == preferences.color)
  #expect(restored.appearance == .dark)
  restored.color = BackdropRGB(red: 1, green: 0.9, blue: 0.8)
  #expect(restored.appearance == .light)
  restored.style = .black
  #expect(BackdropPreferences(defaults: defaults).style == .black)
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
  #expect(BackdropPreferences(defaults: defaults, directory: directory).style == .black)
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

