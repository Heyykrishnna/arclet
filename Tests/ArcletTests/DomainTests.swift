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
  original.toggleTask(task.id)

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

