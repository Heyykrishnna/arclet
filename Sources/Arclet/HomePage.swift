import SwiftUI

struct HomePage: View {
  let workspace: Workspace
  let accent: Color
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.notchSnapshot) private var snapshot

  private var media: MediaController { workspace.media }
  private var motionEnabled: Bool { !reducedMotion && !systemReducedMotion }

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
    let artColor = media.albumTheme?.primary.color ?? accent
    let secondaryColor = media.albumTheme?.secondary.color ?? artColor
    let isPlaying = media.track?.playing == true
    return Card(
      tint: accent, padding: 13, albumTheme: media.albumTheme, playing: isPlaying
    ) {
      HStack(spacing: 15) {
        Button {
          feedback(.selection)
          if media.track != nil {
            media.focusSource()
          } else {
            workspace.select(.media)
          }
        } label: {
          ZStack {
            if isPlaying && motionEnabled && !snapshot {
              TimelineView(.animation(minimumInterval: 1.0 / 24, paused: false)) { context in
                let wave = (sin(context.date.timeIntervalSinceReferenceDate * 2.1) + 1) * 0.5
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                  .fill(artColor.opacity(0.22 + wave * 0.16))
                  .frame(width: 74, height: 74)
                  .blur(radius: 10 + wave * 4)
                  .scaleEffect(0.96 + wave * 0.08)
              }
              .allowsHitTesting(false)
            }
            PlayerArt(
              artwork: media.artwork ?? media.favicon,
              badge: media.artwork != nil ? media.favicon : nil,
              tint: artColor, size: 74)
          }
          .scaleEffect(isPlaying && motionEnabled ? 1.015 : 1)
          .animation(motionEnabled ? .spring(NotchMotion.page) : nil, value: isPlaying)
        }
        .buttonStyle(SurfaceButton(restingGlass: false))
        .help(media.track.map { "Open \($0.player.rawValue)" } ?? "Open media")
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .top) {
            Text(
              media.track?.title
                ?? (media.isSwitchingSource ? "Switching player…" : "Nothing playing")
            )
            .font(.system(size: 22, weight: .bold)).tracking(-0.45)
            .lineLimit(1).minimumScaleFactor(0.72)
            Spacer(minLength: 0)
            GlyphButton(icon: "arrow.up.right", title: "Open media", size: 23) {
              workspace.select(.media)
            }
          }
          HStack(spacing: 5) {
            if let track = media.track, track.player.isBrowser {
              if let favicon = media.favicon {
                Image(nsImage: favicon)
                  .resizable()
                  .interpolation(.high)
                  .scaledToFit()
                  .frame(width: 11, height: 11)
                  .clipShape(RoundedRectangle(cornerRadius: 2.5))
              } else {
                Image(systemName: track.player.icon).font(.system(size: 10))
              }
            }
            Text(playerSubtitle)
              .font(.system(size: 12, weight: .medium))
              .foregroundStyle(Ink.secondary)
              .lineLimit(media.track == nil ? 2 : 1)
          }
          Spacer(minLength: 2)
          if let track = media.track {
            HomePlaybackStage(
              track: track,
              media: media,
              primary: artColor,
              secondary: secondaryColor,
              reactive: workspace.reactiveWave,
              motionEnabled: motionEnabled,
              snapshot: snapshot,
              openLyrics: { workspace.showMediaLyrics() }
            )
          } else {
            ActionButton(
              title: media.hasConnection ? "Open media" : "Connect player",
              icon: "play.circle", tint: accent
            ) { workspace.select(.media) }
          }
        }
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
