import SwiftUI

enum MediaPresentation: CaseIterable {
  case player, split, focused

  var previous: Self {
    self == .focused ? .split : .player
  }
}

struct MediaPage: View {
  let workspace: Workspace
  let accent: Color
  @ViewState private var scrub: Double?
  @ViewState private var showingPlaybackHelp = false
  @ViewState private var showingMixer = false
  @Environment(\.notchPopoverChanged) private var popoverChanged
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var media: MediaController { workspace.media }

  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.media)
  }

  var body: some View {
    GeometryReader { proxy in
      let mode = workspace.mediaPresentation
      let spacing: CGFloat = 10
      let playerWidth = (proxy.size.width - spacing) * 0.48
      let splitWidth = max(0, proxy.size.width - spacing - playerWidth)
      ZStack(alignment: .topLeading) {
        if mode != .focused {
          playback
            .frame(width: mode == .player ? proxy.size.width : max(0, playerWidth))
            .transition(.offset(x: -18).combined(with: .opacity))
        }
        if mode != .player {
          Card(tint: accent, padding: 10) {
            MediaLyricsCard(
              workspace: workspace, accent: accent, scrub: scrub,
              focused: mode == .focused
            )
          }
          .frame(width: mode == .focused ? proxy.size.width : splitWidth)
          .offset(x: mode == .focused ? 0 : playerWidth + spacing)
          .transition(.offset(x: 28).combined(with: .opacity))
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
      .clipped()
      .animation(motion, value: mode)
    }
    .onChange(of: media.track?.signature) { scrub = nil }
    .onChange(of: workspace.mediaPresentation) {
      if workspace.mediaPresentation == .focused { scrub = nil }
    }
  }

  private var playback: some View {
    Card(tint: accent, padding: 10, albumTheme: media.albumTheme) {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          if let track = media.track {
            PlaybackWave(
              track: track, theme: media.albumTheme, fallback: accent,
              meter: media.meter, reactive: workspace.reactiveWave
            )
            .frame(width: 15, height: 10)
          }
          Spacer(minLength: 0)
          if let message = media.message { playbackHelp(message) }
          playerMenu
          if workspace.showMediaOutputPicker {
            nearbyBluetooth
            outputMenu
          }
          mixerButton
          GlyphButton(
            icon: "pip",
            title: workspace.floatingPlayerVisible
              ? "Hide floating player" : "Show floating player",
            size: 23
          ) { workspace.floatingPlayerVisible.toggle() }
          .accessibilityAddTraits(workspace.floatingPlayerVisible ? .isSelected : [])
        }
        .frame(height: 25)

        Group {
          if let track = media.track {
            playing(track)
          } else if let chosen = media.chosenPlayer {
            selectedSource(chosen)
          } else {
            connect
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(motion, value: media.track?.signature)
        .animation(motion, value: media.chosenPlayer)
      }
    }
  }

  private func playbackHelp(_ message: String) -> some View {
    Button {
      showingPlaybackHelp = true
    } label: {
      Label(
        media.browserSetupPlayer == nil ? "Playback help" : "Browser setup",
        systemImage: "exclamationmark.circle"
      )
      .font(.system(size: 10, weight: .medium))
      .lineLimit(1)
      .padding(.horizontal, 6)
      .frame(height: 23)
      .contentShape(Rectangle())
    }
    .foregroundStyle(Ink.secondary)
    .buttonStyle(SurfaceButton(restingGlass: false))
    .help(message)
    .popover(isPresented: $showingPlaybackHelp, arrowEdge: .top) {
      VStack(alignment: .leading, spacing: 10) {
        Text(message).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
        if let player = media.browserSetupPlayer {
          HStack(spacing: 6) {
            ActionButton(
              title: "Open \(player == .chrome ? "Chrome" : player.rawValue)",
              icon: "arrow.up.right"
            ) {
              showingPlaybackHelp = false
              media.open(player)
            }
            ActionButton(title: "Check again", icon: "arrow.clockwise") {
              showingPlaybackHelp = false
              media.refresh()
            }
          }
        }
      }
      .frame(width: 250, alignment: .leading)
      .padding(12)
      .background(Ink.popover)
    }
    .onChange(of: showingPlaybackHelp) { workspace.popoverOpen = showingPlaybackHelp }
    .onDisappear {
      if showingPlaybackHelp {
        showingPlaybackHelp = false
        workspace.popoverOpen = false
      }
    }
  }

  private var playerMenu: some View {
    return HStack(spacing: 6) {
      if let track = media.track, track.player.isBrowser {
        GlyphButton(
          icon: "arrow.up.forward.app", title: "Open \(track.player.rawValue) tab", size: 23
        ) {
          media.focusSource()
        }
      }
      GlassMenu(
        title: "Player",
        value: media.chosenPlayer?.rawValue ?? media.track?.player.rawValue ?? "Automatic",
        choices: [
          GlassChoice(title: "Automatic", icon: "sparkle", selected: media.chosenPlayer == nil) {
            media.useAutomaticSource()
          }
        ]
          + media.availableSources.flatMap { player in
            [
              GlassChoice(
                title: media.isConnected(player)
                  ? "Use \(player.rawValue)" : "Connect \(player.rawValue)",
                icon: player.icon,
                selected: media.chosenPlayer == player
              ) {
                media.connect(player)
              },
              GlassChoice(title: "Open \(player.rawValue)", icon: "arrow.up.right") {
                media.open(player)
              },
            ]
          }
      )
    }
  }

  private func playing(_ track: Track) -> some View {
    let seekable = track.duration > 0 && track.playbackRate != nil
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Button {
          media.focusSource()
        } label: {
          PlayerArt(
            artwork: media.artwork ?? media.favicon,
            badge: media.artwork != nil ? media.favicon : nil,
            tint: media.albumTheme?.primary.color ?? accent,
            size: workspace.density == .standard ? 48 : 62)
        }
        .buttonStyle(SurfaceButton(restingGlass: false))
        .help("Focus \(track.player.rawValue)")
        VStack(alignment: .leading, spacing: 1) {
          HStack(spacing: 3) {
            Text(track.title)
              .font(.system(size: workspace.density == .standard ? 16 : 18, weight: .semibold))
              .lineLimit(1)
              .layoutPriority(1)
            let expanded = workspace.mediaPresentation != .player
            GlyphButton(
              icon: expanded || hasLyrics ? "quote.bubble.fill" : "quote.bubble",
              title: expanded ? "Hide lyrics" : "Show lyrics",
              color: Ink.text,
              size: 25, animatesIcon: true
            ) {
              workspace.mediaPresentation = expanded ? .player : .split
            }
            .accessibilityAddTraits(expanded ? .isSelected : [])
          }
          HStack(spacing: 5) {
            if track.player.isBrowser {
              if let favicon = media.favicon {
                Image(nsImage: favicon)
                  .resizable()
                  .interpolation(.high)
                  .scaledToFit()
                  .frame(width: 11, height: 11)
                  .clipShape(RoundedRectangle(cornerRadius: 2.5))
              } else {
                Image(systemName: track.player.icon).font(.system(size: 9))
              }
            } else if track.player.isLocalPlayer {
              Image(systemName: track.player.icon).font(.system(size: 9))
            }
            Text(track.artist.isEmpty ? track.siteName ?? track.player.rawValue : track.artist)
              .font(.system(size: 11)).lineLimit(1)
          }
          .foregroundStyle(Ink.secondary)
        }
        Spacer(minLength: 0)
      }
      if seekable {
        PlaybackSeekBar(media: media, track: track, accent: accent, scrub: $scrub)
      } else {
        Color.clear.frame(height: 22).accessibilityHidden(true)
      }
      HStack(spacing: 6) {
        Spacer(minLength: 0)
        if track.player.supportsTransportCommands {
          if seekable {
            GlyphButton(icon: "gobackward.10", title: "Back 10 seconds", size: 23) {
              media.action(.seek(max(0, track.elapsed(at: Date()) - 10)))
            }
          }
          PlaybackButtons(media: media, tint: accent)
          if seekable {
            GlyphButton(icon: "goforward.10", title: "Forward 10 seconds", size: 23) {
              media.action(.seek(min(track.duration, track.elapsed(at: Date()) + 10)))
            }
          }
        } else {
          ActionButton(title: "Open \(track.player.rawValue)", icon: "arrow.up.right", tint: accent)
          {
            media.focusSource()
          }
        }
        Spacer(minLength: 0)
      }
      .frame(height: 28)
    }
  }

  private func selectedSource(_ player: Player) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 7) {
        if media.isSwitchingSource {
          ProgressView().controlSize(.small).accessibilityHidden(true)
        } else {
          Image(systemName: player.icon).font(.system(size: 14))
        }
        Text(
          media.isSwitchingSource
            ? "Connecting to \(player.rawValue)…" : "Nothing playing in \(player.rawValue)"
        )
        .font(.system(size: 15, weight: .semibold))
        .lineLimit(2)
      }
      if !media.isSwitchingSource {
        Text(media.message ?? "Start playback in this player to control it here.")
          .font(.system(size: 11)).foregroundStyle(Ink.secondary).lineLimit(2)
        ActionButton(title: "Open \(player.rawValue)", icon: "arrow.up.right", tint: accent) {
          media.open(player)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var connect: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Choose a player").font(.system(size: 17, weight: .semibold)).tracking(-0.3)
      Text("Connect a player or play media in a supported browser.")
        .font(.system(size: 11)).foregroundStyle(Ink.secondary)
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 6) {
        ActionButton(title: "Apple Music", icon: "music.note", tint: accent) {
          media.connect(.music)
        }
        ActionButton(title: "Spotify", icon: "waveform") { media.connect(.spotify) }
        if let browser = media.runningPlayers.first(where: \.isBrowser) {
          ActionButton(title: browser.rawValue, icon: browser.icon) { media.connect(browser) }
        } else {
          ActionButton(title: "Chrome", icon: "globe") { media.connect(.chrome) }
        }
      }.liquidGroup()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private var mixerButton: some View {
    Button {
      showingMixer.toggle()
    } label: {
      Label("Mixer", systemImage: "slider.horizontal.3")
        .font(.system(size: 10, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 6)
        .frame(height: 23)
        .contentShape(Rectangle())
    }
    .buttonStyle(SurfaceButton(selected: showingMixer, accent: accent))
    .accessibilityLabel("App volume mixer")
    .help("Adjust the volume of individual audio apps")
    .popover(isPresented: $showingMixer, arrowEdge: .top) {
      AppAudioMixerPanel(mixer: workspace.appAudioMixer, audio: workspace.audio, accent: accent)
    }
    .onChange(of: showingMixer) { _, shown in popoverChanged(shown) }
    .onDisappear {
      if showingMixer { popoverChanged(false) }
    }
  }

  private var hasLyrics: Bool {
    switch media.lyricController.state {
    case .synced, .plain: true
    default: false
    }
  }

  @ViewBuilder private var nearbyBluetooth: some View {
    let audio = workspace.audio
    if audio.selectedOutput?.isBluetooth != true,
      let device = audio.devices.first(where: \.isBluetooth)
    {
      Image(systemName: device.icon)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(accent)
        .help("\(device.name) connected")
        .accessibilityLabel("\(device.name), Bluetooth connected")
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }
  }

  private var outputMenu: some View {
    let audio = workspace.audio
    let output = audio.selectedOutput
    return GlassMenu(
      title: "Audio output", icon: output?.icon ?? "speaker.wave.2",
      choices: audio.devices.map { device in
        GlassChoice(
          title: device.name, key: "audio-\(device.id)", icon: device.icon,
          selected: device.id == audio.selected
        ) { audio.select(device) }
      }
    )
    .disabled(audio.devices.isEmpty)
    .accessibilityValue(output?.name ?? "Unavailable")
    .help(audio.message ?? output?.name ?? "Choose an audio output")
    .animation(motion, value: output?.id)
  }
}

struct PlaybackSeekBar: View {
  let media: MediaController
  let track: Track
  let accent: Color
  @Binding var scrub: Double?
  var permitsAction: () -> Bool = { true }

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !track.playing || scrub != nil)) {
      context in
      HStack(spacing: 4) {
        LiquidSlider(
          title: "Playback position",
          value: Binding(
            get: { track.elapsed(at: context.date) },
            set: { destination in
              if permitsAction(), media.track?.signature == track.signature {
                media.action(.seek(destination))
              }
            }),
          range: 0...track.duration, increment: 5, readout: .time, accent: accent, height: 23,
          onPreview: { position in
            if media.track?.signature == track.signature, scrub != position { scrub = position }
          }
        )
        .id(track.signature)
        let remaining = max(
          0, Int(ceil(track.duration - (scrub ?? track.elapsed(at: context.date)))))
        Text("-" + Workspace.clockText(remaining))
          .lineLimit(1)
          .frame(width: 48, alignment: .trailing)
          .accessibilityLabel("\(Workspace.clockText(remaining)) remaining")
      }
      .font(.system(size: 10, design: .monospaced))
      .foregroundStyle(Ink.secondary)
    }
  }
}
