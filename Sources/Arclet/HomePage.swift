import SwiftUI

struct HomePage: View {
  let workspace: Workspace
  let accent: Color
  private var media: MediaController { workspace.media }

  var body: some View {
    VStack(spacing: 9) {
      HStack(spacing: 9) {
        player.frame(maxWidth: .infinity)
        VStack(spacing: 9) {
          timer
          agenda
        }.frame(maxWidth: .infinity)
      }
      quickActions.frame(height: 32)
    }
  }

  private var player: some View {
    let artColor = media.albumTheme?.primary.color ?? accent
    return Card(tint: accent, padding: 13, albumTheme: media.albumTheme) {
      HStack(spacing: 15) {
        Button {
          if media.track != nil {
            media.focusSource()
          } else {
            workspace.select(.media)
          }
        } label: {
          PlayerArt(
            artwork: media.artwork ?? media.favicon,
            badge: media.artwork != nil ? media.favicon : nil,
            tint: artColor, size: 92)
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
              .font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
          }
          Spacer(minLength: 0)
          if let track = media.track {
            HStack(spacing: 5) {
              PlaybackButtons(media: media, tint: accent)
              Spacer(minLength: 0)
              if track.duration > 0 {
                Text(Workspace.clockText(Int(track.elapsed(at: workspace.date))))
                  .font(.system(size: 10, design: .monospaced)).foregroundStyle(Ink.secondary)
              } else if let site = track.siteName {
                Text(site)
                  .font(.system(size: 10, weight: .medium)).foregroundStyle(Ink.secondary)
                  .lineLimit(1)
              }
            }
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
    Button(action: action) {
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
