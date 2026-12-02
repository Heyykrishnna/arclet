import SwiftUI

struct MediaLyricsCard: View {
  let workspace: Workspace
  let accent: Color
  let scrub: Double?
  @ViewState private var follow = true

  private var media: MediaController { workspace.media }
  private var lyrics: LyricsController { media.lyricController }

