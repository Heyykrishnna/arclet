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
