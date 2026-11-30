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
        PlayerArt(artwork: media.artwork, tint: artColor, size: 92)
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .top) {
            Text(media.track?.title ?? "Nothing playing")
              .font(.system(size: 22, weight: .bold)).tracking(-0.45)
              .lineLimit(1).minimumScaleFactor(0.72)
            Spacer(minLength: 0)
            GlyphButton(icon: "arrow.up.right", title: "Open media", size: 23) {
              workspace.select(.media)
            }
          }
          Text(
            media.track?.artist.isEmpty == false
              ? media.track?.artist ?? ""
              : media.track?.player.rawValue ?? "Apple Music or Spotify"
          )
          .font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
          Spacer(minLength: 0)
          if media.track != nil {
            HStack(spacing: 5) {
              PlaybackButtons(media: media, tint: accent)
              Spacer(minLength: 0)
              Text(Workspace.clockText(Int(media.track?.elapsed(at: workspace.date) ?? 0)))
                .font(.system(size: 10, design: .monospaced)).foregroundStyle(Ink.secondary)
            }
          } else {
            ActionButton(
              title: media.hasConnection ? "Open media" : "Connect player",
              icon: "play.circle", tint: accent
            ) { workspace.select(.media) }
          }
        }
      }
    }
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
        .buttonStyle(.plain)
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

