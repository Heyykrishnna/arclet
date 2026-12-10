import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func agentHistoryCountsDailyDeltasAndDeduplicatesClaudeMessages() throws {
  let fixture = FileManager.default.temporaryDirectory.appendingPathComponent(
    "arclet-week-\(UUID())")
  defer { try? FileManager.default.removeItem(at: fixture) }
  let paths = AgentUsagePaths(home: fixture, environment: [:], support: fixture)
  let codex = paths.codexHome.appendingPathComponent("sessions")
  let claude = paths.claudeHome.appendingPathComponent("projects")
  try FileManager.default.createDirectory(at: codex, withIntermediateDirectories: true)
  try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
  let codexLog = """
    {"type":"event_msg","timestamp":"2026-12-02T10:00:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":120},"last_token_usage":{"total_tokens":20}}}}
    {"type":"event_msg","timestamp":"2026-12-02T10:00:04Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":120},"last_token_usage":{"total_tokens":20}}}}
    {"type":"event_msg","timestamp":"2026-12-03T10:00:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":173},"last_token_usage":{"total_tokens":53}}}}
    """
  let claudeLog = """
    {"type":"assistant","timestamp":"2026-12-03T10:00:00Z","message":{"id":"abc","model":"claude-opus-4-6","usage":{"input_tokens":20,"output_tokens":10}}}
    {"type":"assistant","timestamp":"2026-12-03T10:00:01Z","message":{"id":"abc","model":"claude-opus-4-6","usage":{"input_tokens":20,"output_tokens":35}}}
    {"type":"assistant","timestamp":"2026-12-03T10:00:02Z","message":{"id":"synthetic","model":"<synthetic>","usage":{"input_tokens":99,"output_tokens":0}}}
    """
  let codexURL = codex.appendingPathComponent("session.jsonl")
  let claudeURL = claude.appendingPathComponent("session.jsonl")
  try Data(codexLog.utf8).write(to: codexURL)
  try Data(claudeLog.utf8).write(to: claudeURL)
  let now = try #require(ISO8601DateFormatter().date(from: "2026-12-04T12:00:00Z"))
  for file in [codexURL, claudeURL] {
    try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: file.path)
  }
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let codexWeek = AgentUsageLogs.history(
    paths: paths, provider: .codex, now: now, calendar: calendar)
  let claudeWeek = AgentUsageLogs.history(
    paths: paths, provider: .claude, now: now, calendar: calendar)
  #expect(codexWeek.map(\.tokens) == [nil, nil, nil, nil, 20, 53, nil])
  #expect(claudeWeek.map(\.tokens) == [nil, nil, nil, nil, nil, 55, nil])
}

@Test @MainActor
func eventReminderExtendsTheCollapsedPanelAndKeepsTheMinuteCountdownSeparate() throws {
  let now = Date(timeIntervalSince1970: 1_000_000)
  let event = AgendaEvent(
    id: "standup", title: "Team standup", calendar: "Work", start: now.addingTimeInterval(280),
    end: now.addingTimeInterval(1_000), allDay: false, join: nil)
  #expect(AgendaController.upcomingCountdown(in: [event], at: now) == nil)
  let reminder = try #require(AgendaController.upcomingCountdown(in: [event], at: now, window: 300))
  #expect(reminder.secondsRemaining == 280)
  let layout = PanelLayout()
  let regular = layout.compactSize(showsPower: false)
  let notice = layout.compactSize(showsPower: false, showsBottomRow: true)
  #expect(notice.height == regular.height + PanelLayout.noticeHeight)
  #expect(notice.width > regular.width)

  let view = VStack(spacing: 1) {
    NotchNoticeRow(notice: .calendar(reminder), accent: .cyan, now: now)
    NotchNoticeRow(
      notice: .audioRoute(AudioOutput(id: 8, name: "AirPods Pro", isBluetooth: true)),
      accent: .cyan, now: now)
    NotchNoticeRow(notice: .sound(0.78, muted: false), accent: .cyan, now: now)
    NotchNoticeRow(notice: .brightness(0.62), accent: .cyan, now: now)
  }
  .frame(width: notice.width)
  .background(Color.black)
  let image = try #require(ImageRenderer(content: view).cgImage)
  #expect(image.width == Int(notice.width))
  #expect(image.height == Int(PanelLayout.noticeHeight * 4) + 3)
  if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
    let png = try #require(
      NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("notch-notices.png"))
  }
}

@MainActor
func renderNotchWidget<Content: View>(_ content: Content, size: CGSize) async throws
  -> NSBitmapImageRep
{
  let frame = CGRect(origin: .zero, size: size)
  let hosting = NSHostingView(rootView: content)
  let window = NSWindow(
    contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
  window.contentView = hosting
  await Task.yield()
  hosting.layoutSubtreeIfNeeded()
  let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: frame))
  hosting.cacheDisplay(in: frame, to: bitmap)
  return bitmap
}
