import SwiftUI

struct LockScreenPlayerView: View {
  let workspace: Workspace
  let showsLyrics: Bool
  let permitsAction: () -> Bool
  @ViewState private var follow = true
  @ViewState private var scrub: Double?
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var media: MediaController { workspace.media }
  private var accent: Color { media.albumTheme?.primary.color ?? workspace.accentColor(for: .dark) }
  private var motion: Animation? {
    workspace.reduceMotion || systemReducedMotion ? nil : .easeInOut(duration: 0.22)
  }

  var body: some View {
    VStack(spacing: 4) {
      if let track = media.track, track.player.isPrimaryMusicPlayer {
        header(track)
          .padding(.top, 11)
        if track.duration > 0, track.playbackRate != nil {
          PlaybackSeekBar(
            media: media, track: track, accent: accent, scrub: $scrub, permitsAction: permitsAction)
        }
        PlaybackButtons(media: media, tint: accent, large: true, permitsAction: permitsAction)
        if showsLyrics {
          Divider().padding(.top, 5)
          lyricContent(track)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
    }
    .padding(.horizontal, 14)
    .padding(.bottom, 9)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background {
      PlayerGlassBackdrop(finish: workspace.surface, theme: media.albumTheme, motion: motion)
    }
    .foregroundStyle(Ink.text)
    .environment(\.colorScheme, .dark)
    .environment(\.notchGlassFinish, workspace.surface)
    .environment(\.notchReducedMotion, workspace.reduceMotion)
    .onChange(of: media.track?.signature) {
      scrub = nil
      follow = true
    }
  }

  private func header(_ track: Track) -> some View {
    HStack(spacing: 11) {
      ZStack {
        PlayerArt(artwork: media.artwork, tint: accent, size: 44)
          .id(media.artwork != nil)
          .transition(motion == nil ? .identity : .opacity)
      }
      .animation(motion, value: media.artwork != nil)
      VStack(alignment: .leading, spacing: 3) {
        Text(track.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
        Text(track.artist.isEmpty ? track.player.rawValue : track.artist)
          .font(.system(size: 11)).lineLimit(1).foregroundStyle(Ink.secondary)
      }
      Spacer(minLength: 0)
      if !follow {
        GlyphButton(icon: "location", title: "Follow playback", size: 25) { follow = true }
      }
    }
  }

  @ViewBuilder private func lyricContent(_ track: Track) -> some View {
    switch media.lyricController.state {
    case .synced(let lines, _) where track.playbackRate != nil:
      SyncedLyricsView(
        lines: lines, track: track, scrub: scrub, accent: accent, style: .floating, follow: $follow
      ) { time in
        if permitsAction(), media.track?.signature == track.signature {
          media.action(.seek(time))
        }
      }
      .id(track.signature)
    case .plain(let text, _):
      ScrollView {
        Text(text)
          .font(.system(size: 15, weight: .medium))
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(8)
      }
    case .loading:
      Label("Finding lyrics…", systemImage: "quote.bubble")
        .font(.system(size: 12)).foregroundStyle(Ink.secondary)
    case .instrumental:
      Text("Instrumental track").font(.system(size: 12)).foregroundStyle(Ink.secondary)
    default:
      Text("Lyrics unavailable").font(.system(size: 12)).foregroundStyle(Ink.secondary)
    }
  }
}
