import SwiftUI

struct HomePage: View {
  let workspace: Workspace
  let accent: Color
  @Environment(\.notchFeedback) private var feedback

  private var media: MediaController { workspace.media }

  var body: some View {
    VStack(spacing: 9) {
      HStack(spacing: 9) {
        player.frame(maxWidth: .infinity)
        VStack(spacing: 9) {
          timer
          agenda
        }.frame(maxWidth: .infinity)
        SystemMonitorCards(active: workspace.expanded && workspace.tab == .home)
          .frame(width: workspace.density == .standard ? 155 : 174)
      }
      quickActions.frame(height: 32)
    }
  }

  private var player: some View {
    let track = media.track
    let albumTheme = media.artwork == nil ? nil : media.albumTheme
    let artworkSize: CGFloat = workspace.density == .standard ? 74 : 86
    let title = track?.title ?? (media.isSwitchingSource ? "Switching player…" : "Nothing playing")
    return Button {
      feedback(.selection)
      workspace.select(.media)
    } label: {
      Card(tint: accent, padding: 13, albumTheme: albumTheme) {
        HStack(spacing: 14) {
          PlayerArt(
            artwork: media.artwork, tint: albumTheme?.primary.color ?? accent, size: artworkSize)
          VStack(alignment: .leading, spacing: 4) {
            Text(title)
              .font(.system(size: 20, weight: .bold))
              .tracking(-0.35)
              .lineLimit(2)
              .minimumScaleFactor(0.82)
            if let artist = track?.artist, !artist.isEmpty {
              Text(artist)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Ink.secondary)
                .lineLimit(2)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .animation(.spring(NotchMotion.page), value: media.track?.signature)
    }
  }

  private var playerSubtitle: String {
    guard let track = media.track else {
      return media.chosenPlayer?.rawValue ?? "Apple Music, Spotify, or Chrome"
    }
    if !track.artist.isEmpty {
      if track.player.isBrowser, let site = track.siteName,
        track.artist.caseInsensitiveCompare(site) != .orderedSame
      {
        return "\(track.artist) · \(site)"
      }
      return track.artist
    }
    return track.siteName ?? track.player.rawValue
  }

  private var timer: some View {
    Card(padding: 10) {
      HStack(spacing: 9) {
        Image(systemName: "timer").font(.system(size: 17, weight: .light)).foregroundStyle(accent)
          .frame(width: 29, height: 29).background(
            accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
        Button {
          workspace.select(.focus)
        } label: {
          DotClock(time: workspace.timerText, color: accent)
            .frame(width: 90, height: 20)
        }
        .buttonStyle(SurfaceButton(restingGlass: false))
        .accessibilityLabel("Open focus timer")
        .accessibilityValue(workspace.timerText)
        Spacer()
        GlyphButton(
          icon: workspace.timer.deadline == nil ? "play.fill" : "pause.fill",
          title: workspace.timer.deadline == nil ? "Start timer" : "Pause timer", color: accent
        ) {
          workspace.toggleTimer()
        }
      }.frame(maxHeight: .infinity)
    }
  }

  private var agenda: some View {
    Card(padding: 10) {
      HStack(spacing: 9) {
        Button {
          workspace.select(.calendar)
        } label: {
          HStack(spacing: 9) {
            Image(systemName: "calendar").font(.system(size: 16, weight: .light)).foregroundStyle(
              Ink.secondary
            )
            .frame(width: 29, height: 29).background(
              Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 2) {
              Text(
                nextEvent?.title
                  ?? (workspace.agenda.authorized ? "You're all clear" : "Connect Calendar")
              )
              .font(.system(size: 12, weight: .medium)).lineLimit(1)
              if let event = nextEvent, !event.allDay {
                HStack(spacing: 5) {
                  Text(event.start, format: .dateTime.hour().minute())
                  if let countdown = workspace.upcomingEventCountdown,
                    countdown.event.id == event.id
                  {
                    Text("in \(Workspace.clockText(countdown.secondsRemaining))")
                      .foregroundStyle(accent)
                  }
                }
                .font(.system(size: 10, design: .monospaced)).foregroundStyle(Ink.secondary)
              }
            }
            Spacer(minLength: 1)
          }
          .frame(maxHeight: .infinity)
          .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButton(restingGlass: false))
        if let join = nextEvent?.join {
          ActionButton(title: "Join", icon: "video", tint: accent) {
            NSWorkspace.shared.open(join)
          }
        } else {
          GlyphButton(icon: "chevron.right", title: "Open agenda", size: 22) {
            workspace.select(.calendar)
          }
        }
      }.frame(maxHeight: .infinity)
    }
  }

  private var nextEvent: AgendaEvent? {
    workspace.agenda.todayEvents.first { $0.end > workspace.date }
  }

  private var quickActions: some View {
    HStack(spacing: 7) {
      shortcut(
        "Shelf", icon: "tray", detail: workspace.files.isEmpty ? nil : "\(workspace.files.count)"
      ) {
        workspace.select(.shelf)
      }
      shortcut("Notes", icon: "note.text") { workspace.select(.tools, tool: .notes) }
      shortcut("Prompter", icon: "text.alignleft") { workspace.select(.tools, tool: .prompter) }
      shortcut("Mirror", icon: "video") { workspace.select(.tools, tool: .mirror) }
      shortcut(
        "Clipboard", icon: "list.clipboard",
        detail: workspace.clipboard.isEmpty ? nil : "\(workspace.clipboard.count)"
      ) {
        workspace.select(.tools, tool: .clipboard)
      }
    }
  }

  private func shortcut(
    _ title: String, icon: String, detail: String? = nil, action: @escaping () -> Void
  ) -> some View {
    Button {
      feedback(.selection)
      action()
    } label: {
      HStack(spacing: 5) {
        Image(systemName: icon).font(.system(size: 11, weight: .medium)).foregroundStyle(accent)
        Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1)
        if let detail {
          Text(detail).font(.system(size: 9, weight: .medium, design: .monospaced)).foregroundStyle(
            Ink.secondary)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(RoundedRectangle(cornerRadius: 8).fill(Ink.card))
      .contentShape(Rectangle())
    }.buttonStyle(SurfaceButton(radius: 8, restingGlass: false))
  }
}

private struct HomePlaybackStage: View {
  let track: Track
  let media: MediaController
  let primary: Color
  let secondary: Color
  let reactive: Bool
  let motionEnabled: Bool
  let snapshot: Bool
  let openLyrics: () -> Void

  @ViewState private var dragProgress: Double?
  @ViewState private var lastDetent: Int?
  @ViewState private var hoveringProgress = false
  @Environment(\.notchFeedback) private var feedback

  var body: some View {
    let animated = track.playing && !snapshot && motionEnabled
    TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animated)) { context in
      let elapsed = dragProgress.map { $0 * track.duration } ?? track.elapsed(at: context.date)
      let liveLyric = activeLyric(at: elapsed)

      VStack(alignment: .leading, spacing: 6) {
        if let liveLyric {
          Button(action: openLyrics) {
            Text(liveLyric)
              .font(.system(size: 11, weight: .medium))
              .foregroundStyle(Ink.text.opacity(0.88))
              .lineLimit(1)
              .contentTransition(.opacity)
              .animation(motionEnabled ? .easeOut(duration: 0.20) : nil, value: liveLyric)
              .frame(maxWidth: .infinity, alignment: .leading)
              .contentShape(Rectangle())
          }
          .buttonStyle(SurfaceButton(restingGlass: false))
          .help("View synced lyrics")
        }

        if track.duration > 0 {
          progressTrack(elapsed: elapsed)
        }

        HStack(spacing: 5) {
          PlaybackButtons(media: media, tint: primary)
          Spacer(minLength: 0)
          if track.duration > 0 {
            HStack(spacing: 3) {
              Text(Workspace.clockText(Int(elapsed)))
                .foregroundStyle(Ink.text.opacity(0.82))
              Text("/")
              Text(Workspace.clockText(Int(track.duration)))
            }
            .font(.system(size: 10, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(Ink.secondary)
          } else if let site = track.siteName {
            Text(site)
              .font(.system(size: 10, weight: .medium))
              .foregroundStyle(Ink.secondary)
              .lineLimit(1)
          }
        }
      }
    }
  }

  private func activeLyric(at elapsed: Double) -> String? {
    guard case .synced(let lines, _) = media.lyricController.state,
      let index = Lyrics.activeIndex(in: lines, at: elapsed)
    else { return nil }
    return lines[index].text.replacingOccurrences(of: "\n", with: " ")
  }

  private func progressTrack(elapsed: Double) -> some View {
    let fraction = min(1, max(0, elapsed / max(1, track.duration)))
    let seekable = track.playbackRate != nil
    let engaged = dragProgress != nil || (hoveringProgress && seekable)
    return GeometryReader { proxy in
      let width = max(1, proxy.size.width)
      let barHeight: CGFloat = engaged ? 5.5 : 3.5
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Ink.text.opacity(0.14))
          .frame(height: barHeight)
        Capsule()
          .fill(
            LinearGradient(
              colors: [secondary, primary],
              startPoint: .leading,
              endPoint: .trailing)
          )
          .frame(width: max(barHeight, width * fraction), height: barHeight)
          .shadow(color: primary.opacity(track.playing ? 0.42 : 0.14), radius: 4, y: 0)
        if engaged {
          Circle()
            .fill(.white)
            .frame(width: 8, height: 8)
            .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
            .offset(x: min(width - 8, max(0, width * fraction - 4)))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .onHover { hoveringProgress = $0 }
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { value in
            guard seekable else { return }
            let next = min(1, max(0, value.location.x / width))
            dragProgress = next
            let detent = Int((next * 20).rounded())
            if let previous = lastDetent, previous != detent {
              feedback(.sliderStep)
            }
            lastDetent = detent
          }
          .onEnded { value in
            guard seekable else { return }
            let target = min(1, max(0, value.location.x / width))
            dragProgress = nil
            lastDetent = nil
            feedback(.snap)
            media.action(.seek(target * track.duration))
          }
      )
      .animation(motionEnabled ? .spring(NotchMotion.micro) : nil, value: engaged)
    }
    .frame(height: 10)
  }
}
