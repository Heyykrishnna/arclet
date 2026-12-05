import AppKit
import SwiftUI

struct MediaSettings: View {
  @Bindable var workspace: Workspace
  let openMedia: () -> Void
  @Environment(\.notchSnapshot) private var snapshot
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var media: MediaController { workspace.media }

  var body: some View {
    Group {
      SettingsGroup("Media source", icon: "music.note.list") {
        sourceOptions
        if let message = media.message {
          SettingsRow(message, icon: "info.circle") {}
        }
      }
      SettingsGroup("Now playing", icon: "play.circle") {
        SettingsToggle(
          title: "Show paused track", icon: "pause.circle",
          detail: "Keep the album art visible in the compact notch while paused.",
          isOn: $workspace.showPausedTrack
        )
        .disabled(!workspace.showsCompact(.playback))
        SettingsToggle(
          title: "Output device picker", icon: "speaker.wave.2",
          detail: "Show the output selector in the expanded player.",
          isOn: $workspace.showMediaOutputPicker)
        SettingsToggle(
          title: "Detect browser media", icon: "globe",
          detail: "Follow playback from supported browsers.",
          isOn: Binding(
            get: { media.autoDetectBrowsers },
            set: { media.autoDetectBrowsers = $0 }))
        if #available(macOS 14.2, *) {
          SettingsToggle(
            title: "Audio-reactive waveform", icon: "waveform",
            detail: "Use live audio levels with macOS permission.",
            isOn: $workspace.reactiveWave)
        }
      }
      SettingsGroup("Lyrics", icon: "quote.bubble") {
        SettingsToggle(
          title: "Find lyrics automatically", detail: "Look up the current track on LRCLIB.",
          isOn: Binding(
            get: { media.lyricController.automatic },
            set: media.lyricController.setAutomatic))
      }
      ActionButton(title: "Open player and mixer", icon: "arrow.up.right", action: openMedia)
    }
    .onAppear {
      if !snapshot { media.refresh() }
    }
  }

  private var sourceOptions: some View {
    let browserSources = media.availableSources.filter(\.isBrowser)
    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        sourceTile("Automatic", icon: "sparkle", player: nil)
        sourceTile(Player.music.rawValue, icon: Player.music.icon, player: .music)
