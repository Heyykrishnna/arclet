import SwiftUI

struct MediaLyricsCard: View {
  let workspace: Workspace
  let accent: Color
  let scrub: Double?
  @ViewState private var follow = true

  private var media: MediaController { workspace.media }
  private var lyrics: LyricsController { media.lyricController }

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      toolbar
      Divider().overlay(Ink.line)
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      if let error = lyrics.importError {
        Label(error, systemImage: "exclamationmark.circle")
          .font(.system(size: 10)).foregroundStyle(Ink.secondary).lineLimit(1).help(error)
          .frame(height: 14, alignment: .leading)
      } else {
        status.frame(height: 14, alignment: .leading)
      }
    }
    .onChange(of: media.track?.signature) { follow = true }
  }

  private var toolbar: some View {
    HStack(spacing: 4) {
      Text("Lyrics").font(.system(size: 12, weight: .semibold))
      Spacer(minLength: 4)
      if case .synced = lyrics.state, media.track?.playbackRate != nil {
