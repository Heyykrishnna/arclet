import SwiftUI

struct MediaPage: View {
  let workspace: Workspace
  let accent: Color
  @ViewState private var scrub: Double?
  @ViewState private var seeking = false

  private var media: MediaController { workspace.media }

  var body: some View {
    HStack(spacing: 9) {
      Card(tint: accent, padding: 10, albumTheme: media.albumTheme) {
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 6) {
            if let message = media.message {
              Label(message, systemImage: "exclamationmark.circle")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)
                .help(message)
            } else {
              Text("Playback").font(.system(size: 12, weight: .semibold))
            }
            Spacer(minLength: 3)
            playerMenu
          }
          .frame(height: 25)
          Group {
            if let track = media.track { playing(track) } else { connect }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          Rectangle().fill(Ink.line).frame(height: 1)
          outputs
        }
      }
      Card(padding: 10) {
        MediaLyricsCard(workspace: workspace, accent: accent, scrub: scrub)
      }
    }
    .onChange(of: media.track?.signature) {
      scrub = nil
      seeking = false
    }
  }

  private var playerMenu: some View {
    let available = Player.allCases.filter {
      !$0.isBrowser || media.runningPlayers.contains($0) || media.track?.player == $0
    }
    return HStack(spacing: 6) {
      if let track = media.track, track.player.isBrowser {
        GlyphButton(
          icon: "arrow.up.forward.app", title: "Open \(track.player.rawValue) tab", size: 23
        ) {
          media.focusSource()
        }
      }
      GlassMenu(
        title: "Player", value: media.track?.player.rawValue ?? "Source",
        choices: available.flatMap { player in
          [
            GlassChoice(
              title: media.isConnected(player)
                ? "Use \(player.rawValue)" : "Connect \(player.rawValue)",
              icon: player.icon,
              selected: media.track?.player == player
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
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 8) {
        Button {
          media.focusSource()
        } label: {
          PlayerArt(
            artwork: media.artwork ?? media.favicon,
            badge: media.artwork != nil ? media.favicon : nil,
            tint: media.albumTheme?.primary.color ?? accent,
            size: workspace.density == .standard ? 52 : 66)
        }
        .buttonStyle(.plain)
        .help("Focus \(track.player.rawValue)")
        VStack(alignment: .leading, spacing: 3) {
          Text(track.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
          Text(track.artist.isEmpty ? track.player.rawValue : track.artist)
            .font(.system(size: 11)).foregroundStyle(Ink.secondary).lineLimit(1)
          if track.player.isBrowser {
            HStack(spacing: 5) {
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
              Text(
                track.siteName.map { "\($0) · \(track.player.rawValue)" } ?? track.player.rawValue
              )
              .font(.system(size: 10, weight: .medium))
              .lineLimit(1)
            }
            .foregroundStyle(Ink.secondary)
          }
        }
        Spacer(minLength: 2)
        VStack(alignment: .trailing, spacing: 3) {
          PlaybackButtons(media: media, tint: accent)
          if track.duration > 0 && track.playbackRate != nil {
            HStack(spacing: 3) {
              GlyphButton(icon: "gobackward.10", title: "Back 10 seconds", size: 22) {
                media.action(.seek(max(0, track.elapsed(at: Date()) - 10)))
              }
              GlyphButton(icon: "goforward.10", title: "Forward 10 seconds", size: 22) {
                media.action(.seek(min(track.duration, track.elapsed(at: Date()) + 10)))
              }
            }
          }
        }
      }
      if track.duration > 0 && track.playbackRate != nil {
        seekBar(track)
      } else {
        Color.clear.frame(height: 23).accessibilityHidden(true)
      }
    }
  }

  private func seekBar(_ track: Track) -> some View {
    TimelineView(.animation(minimumInterval: 0.1, paused: !track.playing || seeking)) { context in
      let elapsed = min(track.duration, scrub ?? track.elapsed(at: context.date))
      HStack(spacing: 3) {
        Text(Workspace.clockText(Int(elapsed)))
          .frame(width: 44, alignment: .leading)
        LiquidSlider(
          title: "Playback position",
          value: Binding(
            get: { elapsed },
            set: { value in
              if seeking {
                scrub = value
              } else {
                media.action(.seek(value))
              }
            }), range: 0...track.duration, increment: 5,
          valueLabel: Workspace.clockText(Int(elapsed)), accent: accent, height: 23,
          onEditingChanged: { active in
            seeking = active
            if !active, let scrub {
              media.action(.seek(scrub))
              self.scrub = nil
            }
          }
        )
        .id(track.signature)
        Text(Workspace.clockText(Int(track.duration)))
          .frame(width: 44, alignment: .trailing)
      }
      .font(.system(size: 10, design: .monospaced))
      .foregroundStyle(Ink.secondary)
    }
  }

  private var connect: some View {
    VStack(alignment: .leading, spacing: 8) {
      Spacer(minLength: 0)
      Text("Choose a player").font(.system(size: 19, weight: .semibold)).tracking(-0.4)
      Text("Connect Apple Music or Spotify, or play media in Chrome, Safari, or Arc.")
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
      Spacer(minLength: 0)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private var outputs: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 5) {
        Text("Audio output").font(.system(size: 11)).foregroundStyle(Ink.secondary)
        Spacer(minLength: 0)
        if workspace.audio.devices.isEmpty {
          Text("Unavailable").font(.system(size: 10)).foregroundStyle(Ink.secondary)
        } else {
          GlassMenu(
            title: "Audio output",
            value: workspace.audio.devices.first { $0.id == workspace.audio.selected }?.name
              ?? "Choose",
            width: 140,
            choices: workspace.audio.devices.map { device in
              GlassChoice(
                title: device.name, key: "audio-\(device.id)", icon: "speaker.wave.2",
                selected: device.id == workspace.audio.selected
              ) { workspace.audio.select(device) }
            }
          )
        }
      }
      .help(workspace.audio.message ?? "Select your Mac’s current sound output.")
      if workspace.audio.volumeControlSupported {
        HStack(spacing: 5) {
          GlyphButton(
            icon: workspace.audio.muted || workspace.audio.volume < 0.01
              ? "speaker.slash.fill" : "speaker.wave.2.fill",
            title: workspace.audio.muted ? "Unmute output" : "Mute output",
            color: workspace.audio.muted ? accent : Ink.secondary,
            size: 20
          ) {
            workspace.audio.toggleMute()
          }
          LiquidSlider(
            title: "System volume",
            value: Binding(
              get: { workspace.audio.muted ? 0 : workspace.audio.volume },
              set: { workspace.audio.setVolume($0) }),
            range: 0...1, step: 0.02,
            valueLabel: "\(Int((workspace.audio.muted ? 0 : workspace.audio.volume) * 100))%",
            accent: accent
          )
          Text("\(Int((workspace.audio.muted ? 0 : workspace.audio.volume) * 100))%")
            .font(.system(size: 9, design: .monospaced)).foregroundStyle(Ink.secondary)
            .frame(minWidth: 28, alignment: .trailing)
        }
      }
    }
  }

  private var lyricPanel: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Spacer()
        GlyphButton(icon: "arrow.clockwise", title: "Find lyrics now", size: 22) { lyrics.retry() }
          .disabled(media.track == nil || lyrics.state == .loading)
        if lyrics.importing {
          ProgressView().controlSize(.small).accessibilityLabel("Importing lyrics")
        }
        GlyphButton(icon: "square.and.arrow.down", title: "Import LRC lyrics", size: 22) {
          lyrics.chooseFile()
        }.disabled(media.track == nil || lyrics.importing)
      }
      lyricContent.frame(maxWidth: .infinity, maxHeight: .infinity)
      if let message = lyrics.importError {
        Text(message).font(.system(size: 10)).foregroundStyle(Ink.secondary).lineLimit(2)
      }
    }
  }

  @ViewBuilder private var lyricContent: some View {
    switch lyrics.state {
    case .idle:
      EmptyPane(
        icon: "music.note.list", title: "Waiting for playback",
        detail: "Play a track in a connected player.")
    case .loading:
      VStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("Finding lyrics…").font(.system(size: 11)).foregroundStyle(Ink.secondary)
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    case .synced(let lines, let source):
      VStack(alignment: .leading, spacing: 5) {
        SyncedLyricsPanel(
          lines: lines, elapsed: media.track?.elapsed(at: workspace.date) ?? 0,
          accent: accent, reducedMotion: workspace.reduceMotion
        ) { media.action(.seek($0)) }
        sourceLine(source, timing: "Synced")
      }
    case .plain(let text, let source):
      VStack(alignment: .leading, spacing: 5) {
        ScrollView {
          Text(text).font(.system(size: 13, weight: .medium)).lineSpacing(6)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
        sourceLine(source, timing: "Text")
      }
    case .instrumental:
      EmptyPane(icon: "waveform", title: "Instrumental track", detail: "")
    case .unavailable:
      EmptyPane(
        icon: "quote.bubble", title: lyrics.automatic ? "No matching lyrics" : "Auto-lookup is off",
        detail: lyrics.automatic
          ? "Try another track or import an LRC file."
          : "Use Find lyrics now or import an LRC file."
      )
    case .offline:
      EmptyPane(
        icon: "wifi.slash", title: "Lyrics lookup unavailable",
        detail: "Try again or import an LRC file for this track.")
    }
  }

  private func sourceLine(_ source: LyricsSource, timing: String) -> some View {
    HStack(spacing: 5) {
      Image(systemName: timing == "Synced" ? "dot.radiowaves.left.and.right" : "text.alignleft")
      Text("\(timing) · \(source.rawValue)")
    }
    .font(.system(size: 9, weight: .medium)).foregroundStyle(Ink.secondary)
    .accessibilityElement(children: .combine)
  }
}

private struct SyncedLyricsPanel: View {
  let lines: [LyricLine]
  let elapsed: Double
  let accent: Color
  let reducedMotion: Bool
  let seek: (Double) -> Void
  @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
  @Environment(\.colorSchemeContrast) private var contrast
  private var increasedContrast: Bool { contrast == .increased }
  @Environment(\.notchFeedback) private var feedback
  @ViewState private var hovered: Int?
  @ViewState private var follow = true

  private var motion: Animation? {
    reducedMotion || systemReduceMotion ? nil : .spring(NotchMotion.control)
  }

  private var active: Int? { Lyrics.activeIndex(in: lines, at: elapsed) }

  var body: some View {
    ScrollViewReader { reader in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 4) {
          ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
            let current = index == active
            let highlighted = current || hovered == index
            let distance = abs(index - (active ?? 0))
            Button {
              follow = true
              seek(line.time)
              feedback(.selection)
            } label: {
              Text(line.text)
                .font(.system(size: current ? 19 : 14, weight: current ? .bold : .medium))
                .foregroundStyle(highlighted ? Ink.text : Ink.secondary)
                .opacity(highlighted || increasedContrast ? 1 : distance <= 2 ? 0.88 : 0.70)
                .blur(
                  radius: highlighted || increasedContrast || motion == nil
                    ? 0 : distance <= 2 ? 0.2 : 0.7
                )
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(
                  accent.opacity(current ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 7)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(SurfaceButton(accent: accent))
            .onHover { inside in
              if inside { hovered = index } else if hovered == index { hovered = nil }
            }
            .accessibilityAddTraits(current ? .isSelected : [])
            .accessibilityHint("Seek to this line")
            .id(index)
          }
        }
        .padding(.vertical, 25)
      }
      .scrollIndicators(.hidden)
      .mask {
        LinearGradient(
          stops: [
            .init(color: .clear, location: 0), .init(color: .black, location: 0.14),
            .init(color: .black, location: 0.86), .init(color: .clear, location: 1),
          ],
          startPoint: .top, endPoint: .bottom
        )
      }
      .onAppear { reader.scrollTo(active ?? 0, anchor: .center) }
      .onChange(of: active) {
        guard follow else { return }
        withAnimation(motion) { reader.scrollTo(active ?? 0, anchor: .center) }
      }
      .overlay(alignment: .bottomTrailing) {
        GlyphButton(
          icon: follow ? "location.fill" : "location",
          title: follow ? "Pause lyrics following" : "Follow playback",
          color: follow ? accent : Ink.secondary, size: 23
        ) {
          follow.toggle()
          if follow {
            withAnimation(motion) { reader.scrollTo(active ?? 0, anchor: .center) }
          }
        }
        .background(Ink.popover, in: Circle())
      }
      .simultaneousGesture(
        DragGesture(minimumDistance: 8).onChanged { movement in
          if abs(movement.translation.height) > abs(movement.translation.width) { follow = false }
        })
    }
  }
}
