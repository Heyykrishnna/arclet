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
        SettingsToggle(
          title: "Detect local players", icon: "film",
          detail: "Follow QuickTime, Apple TV, VLC, IINA, and other local players.",
          isOn: Binding(
            get: { media.autoDetectLocalPlayers },
            set: { media.autoDetectLocalPlayers = $0 }))
        if #available(macOS 14.2, *) {
          SettingsToggle(
            title: "Audio-reactive waveform", icon: "waveform",
            detail: "Use live audio levels with macOS permission.",
            isOn: $workspace.reactiveWave)
        }
      }
      SettingsGroup("Lyrics", icon: "quote.bubble") {
        SettingsToggle(
          title: "Lyrics in the compact notch", icon: "music.note.list",
          detail: "Show the current timed line beneath the notch during playback.",
          isOn: $workspace.showNotchLyrics
        )
        .disabled(!workspace.showsCompact(.playback))
        SettingsToggle(
          title: "Find lyrics automatically", detail: "Look up the current track on LRCLIB.",
          isOn: Binding(
            get: { media.lyricController.automatic },
            set: media.lyricController.setAutomatic))
      }
      SettingsGroup("Lock Screen", icon: "lock") {
        SettingsToggle(
          title: "Show Lock Screen player", icon: "music.note",
          detail: "Show artwork and controls for Apple Music or Spotify while your Mac is locked.",
          isOn: $workspace.showLockScreenPlayer
        )
        .disabled(!LockScreenSpace.isSupported)
        if LockScreenSpace.isSupported {
          SettingsToggle(
            title: "Show lyrics on the Lock Screen", icon: "quote.bubble",
            detail: "Follow timed lyrics when the display has room.",
            isOn: $workspace.showLockScreenLyrics
          )
          .disabled(!workspace.showLockScreenPlayer)
          if let message = workspace.lockScreenPlayerMessage {
            SettingsRow(message, icon: "info.circle") {}
          }
        } else {
          SettingsRow("The Lock Screen player is unavailable on this Mac.", icon: "info.circle") {}
        }
      }
      ActionButton(title: "Open player and mixer", icon: "arrow.up.right", action: openMedia)
    }
    .onAppear {
      if !snapshot { media.refresh() }
    }
  }

  private var sourceOptions: some View {
    let browserSources = media.availableSources.filter(\.isBrowser)
    let localSources = media.availableSources.filter(\.isLocalPlayer)
    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        sourceTile("Automatic", icon: "sparkle", player: nil)
        sourceTile(Player.music.rawValue, icon: Player.music.icon, player: .music)
        sourceTile(Player.spotify.rawValue, icon: Player.spotify.icon, player: .spotify)
      }
      if !localSources.isEmpty {
        let selected = media.chosenPlayer.flatMap { $0.isLocalPlayer ? $0 : nil }
        SettingsRow("Local player", icon: "film") {
          GlassMenu(
            title: "Local player source", value: selected?.rawValue ?? "Choose",
            choices: localSources.map { player in
              GlassChoice(title: player.rawValue, icon: player.icon, selected: selected == player) {
                media.connect(player)
              }
            })
        }
      }
      if !browserSources.isEmpty {
        let selected = media.chosenPlayer.flatMap { $0.isBrowser ? $0 : nil }
        SettingsRow("Browser", icon: "globe") {
          GlassMenu(
            title: "Browser source", value: selected?.rawValue ?? "Choose",
            choices: browserSources.map { player in
              GlassChoice(title: player.rawValue, icon: player.icon, selected: selected == player) {
                media.connect(player)
              }
            })
        }
      }
    }
    .padding(12)
    .animation(
      workspace.reduceMotion || systemReducedMotion ? nil : .spring(NotchMotion.control),
      value: media.chosenPlayer)
  }

  private func sourceTile(_ title: String, icon: String, player: Player?) -> some View {
    SettingsChoiceTile(
      title: title, selected: media.chosenPlayer == player, tint: SettingsSection.media.tint,
      symbolHeight: 30
    ) {
      sourceSymbol(for: player, fallback: icon)
    } action: {
      if let player { media.connect(player) } else { media.useAutomaticSource() }
    }
  }

  @ViewBuilder private func sourceSymbol(for player: Player?, fallback icon: String) -> some View {
    if player == .music, let image = MediaSourceBranding.musicIcon {
      Image(nsImage: image)
        .resizable()
        .interpolation(.high)
        .scaledToFit()
        .frame(width: 30, height: 30)
    } else if player == .spotify, let image = MediaSourceBranding.spotifyMark {
      Image(nsImage: image)
        .resizable()
        .interpolation(.high)
        .scaledToFit()
        .frame(width: 22, height: 22)
        .frame(width: 30, height: 30)
        .background(.black, in: RoundedRectangle(cornerRadius: 7))
    } else {
      Image(systemName: icon).font(.system(size: 17, weight: .medium))
    }
  }
}

@MainActor
enum MediaSourceBranding {
  static let spotifyMark = load("SpotifyMark")
  static let musicIcon = load("AppleMusic")

  private static func load(_ name: String) -> NSImage? {
    let resources = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
    return resources.url(forResource: name, withExtension: "png")
      .flatMap { NSImage(contentsOf: $0) }
  }
}
