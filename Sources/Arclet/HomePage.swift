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
      .contentShape(RoundedRectangle(cornerRadius: 16))
    }
    .buttonStyle(.plain)
    .help("Open Media")
    .accessibilityHint("Opens Media")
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
