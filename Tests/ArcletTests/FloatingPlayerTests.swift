import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func floatingPlayerKeepsItsTopEdgeAndFitsOnTheCurrentDisplay() {
  let display = CGRect(x: -1280, y: 80, width: 1280, height: 720)
  let compact = FloatingPlayerLayout.frame(in: display, from: nil, presentation: .compact)
  let expanded = FloatingPlayerLayout.frame(in: display, from: compact, presentation: .lyrics)
  let idle = FloatingPlayerLayout.frame(in: display, from: expanded, presentation: .idle)
  #expect(display.contains(compact))
  #expect(display.contains(expanded))
  #expect(expanded.height > compact.height)
  #expect(expanded.maxY == compact.maxY)
  #expect(expanded.minX == compact.minX)
  #expect(idle.height < compact.height && idle.maxY == expanded.maxY)

  let shortDisplay = CGRect(x: 0, y: -400, width: 320, height: 360)
  let relocated = FloatingPlayerLayout.frame(
    in: shortDisplay, from: compact, presentation: .lyrics)
  #expect(shortDisplay.contains(relocated))
  #expect(relocated.height < expanded.height)
  #expect(relocated.width < expanded.width)
}

@Test @MainActor
func compactLyricsRespectPlaybackAndNotchNoticePriority() async throws {
  let suite = "arclet-live-lyrics-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let media = workspace.media
  media.lyricController.setAutomatic(false)
  let track = Track(
    title: "A fixture for the notch", artist: "Arclet", album: "", player: .music,
    playing: true, position: 10, duration: 120, artworkReference: "", sampledAt: Date())
  media.track = track
  await media.lyricController.select(track) { "[00:05]First line\n[00:12]Second line" }?.value

  #expect(workspace.compactLyrics?.lines.count == 2)
  #expect(workspace.hasCompactBottomRow)
  workspace.lowBatteryAlert = .critical
  workspace.battery = BatteryStatus(percent: 5, charging: false)
  #expect(workspace.compactLyrics == nil)
  #expect(workspace.hasCompactBottomRow)
  workspace.lowBatteryAlert = nil
  workspace.showNotchLyrics = false
  #expect(!workspace.hasCompactBottomRow)
  workspace.showNotchLyrics = true
  media.track = track.settingPlayback(false)
  workspace.showPausedTrack = false
  #expect(workspace.compactLyrics == nil)
  workspace.showPausedTrack = true
  #expect(workspace.compactLyrics != nil)
}

@Test @MainActor
func floatingPlayerAndKaraokeRenderAtPanelSizes() async throws {
  let suite = "arclet-player-render-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  let track = Track(
    title: "Evening Light", artist: "Arclet", album: "", player: .music,
    playing: false, position: 10.4, duration: 130, artworkReference: "", sampledAt: Date())
  workspace.media.track = track
  workspace.media.lyricController.setAutomatic(false)
  let lrc = "[00:06]Through an open window\n[00:10]<00:10.00>Evening <00:11.00>light<00:12.00>"
  await workspace.media.lyricController.select(track) { lrc }?.value
  let row = CompactLyricsRow(track: track, lines: Lyrics.parse(lrc), motionEnabled: true)
    .frame(width: 306, height: 36)
    .foregroundStyle(.white)
    .background(.black)
    .environment(\.colorScheme, .dark)
  for presentation in [FloatingPlayerLayout.Presentation.compact, .lyrics] {
    workspace.floatingLyricsVisible = presentation == .lyrics
    let floating = FloatingPlayerView(workspace: workspace, onPresentationChanged: { _ in })
      .frame(width: 348, height: presentation.height)
      .environment(\.notchSnapshot, true)
      .environment(\.notchWindowGlassEnabled, false)
    let content = VStack(spacing: 0) {
      floating
      row
    }
    let size = CGSize(width: 348, height: presentation.height + 36)
    let image = try await renderNotchWidget(content, size: size)
    #expect(image.size == size)
    if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
      let png = try #require(image.representation(using: .png, properties: [:]))
      let name = presentation == .lyrics ? "floating-lyrics.png" : "floating-player.png"
      try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
    }
  }
}
