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

