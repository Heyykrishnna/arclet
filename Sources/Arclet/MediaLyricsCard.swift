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
