import AppKit
import SwiftUI

enum FloatingPlayerLayout {
  enum Presentation {
    case idle, compact, lyrics

    init(showsLyrics: Bool, hasTrack: Bool) {
      self = showsLyrics ? .lyrics : hasTrack ? .compact : .idle
    }

    var height: CGFloat {
      switch self {
      case .idle: 64
      case .compact: 142
      case .lyrics: 386
      }
    }
  }

  static let transitionDuration = 0.24

  static func frame(
    in visible: CGRect, from current: CGRect?, presentation: Presentation
  ) -> CGRect {
    let margin = min(14, max(0, (min(visible.width, visible.height) - 1) / 2))
    let available = visible.insetBy(dx: margin, dy: margin)
    let width = min(348, available.width)
    let height = min(presentation.height, available.height)
    let left = current?.minX ?? available.maxX - width
    let top = current?.maxY ?? available.maxY
    return CGRect(
      x: max(available.minX, min(left, available.maxX - width)),
      y: max(available.minY, min(top - height, available.maxY - height)),
      width: width, height: height)
  }
}

private final class FloatingPlayerPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}

@MainActor
final class FloatingPlayerController {
  private let workspace: Workspace
  private let panel: NSPanel
  private var positioned = false

  init(workspace: Workspace) {
    self.workspace = workspace
    panel = FloatingPlayerPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    panel.title = "Arclet Floating Player"
    panel.isReleasedWhenClosed = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.appearance = NSAppearance(named: .darkAqua)
    panel.level = .floating
    panel.isFloatingPanel = true
    panel.becomesKeyOnlyIfNeeded = false
    panel.hidesOnDeactivate = false
    panel.isMovableByWindowBackground = true
    panel.animationBehavior = .none
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.setAccessibilityLabel("Arclet Floating Player")
  }

  func show() {
    guard !panel.isVisible else { return }
    let hosting = NSHostingView(
      rootView: FloatingPlayerView(workspace: workspace) { [weak self] presentation in
        self?.fitToScreen(presentation: presentation, animated: true)
      })
    hosting.sizingOptions = []
    panel.contentView = hosting
    fitToScreen()
    panel.orderFrontRegardless()
  }

  func hide() {
    panel.orderOut(nil)
    panel.contentView = nil
  }

  func fitToScreen() { fitToScreen(presentation: workspace.floatingPlayerPresentation) }

  private func fitToScreen(
    presentation: FloatingPlayerLayout.Presentation, animated: Bool = false
  ) {
    guard let screen = (positioned ? panel.screen : nil) ?? NSScreen.main else { return }
    let frame = FloatingPlayerLayout.frame(
      in: screen.visibleFrame, from: positioned ? panel.frame : nil, presentation: presentation)
    positioned = true
    guard frame != panel.frame else { return }
    if animated && !workspace.reduceMotion
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = FloatingPlayerLayout.transitionDuration
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        panel.animator().setFrame(frame, display: true)
      }
    } else {
      panel.setFrame(frame, display: true)
    }
  }
}

extension Workspace {
  fileprivate var floatingPlayerPresentation: FloatingPlayerLayout.Presentation {
    .init(showsLyrics: floatingLyricsVisible, hasTrack: media.track != nil)
  }
}

struct FloatingPlayerView: View {
  let workspace: Workspace
  let onPresentationChanged: (FloatingPlayerLayout.Presentation) -> Void
  @ViewState private var follow = true
  @ViewState private var scrub: Double?
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var media: MediaController { workspace.media }
  private var accent: Color { media.albumTheme?.primary.color ?? workspace.accentColor(for: .dark) }
  private var motion: Animation? {
    workspace.reduceMotion || systemReducedMotion
      ? nil : .easeInOut(duration: FloatingPlayerLayout.transitionDuration)
  }

  var body: some View {
    VStack(spacing: 0) {
      header.padding(.horizontal, 14).padding(.vertical, 10)
      if let track = media.track {
        VStack(spacing: 3) {
          if track.player.supportsTransportCommands, track.playbackRate != nil,
            track.duration > 0, !track.needsBrowserSetup
          {
            PlaybackSeekBar(media: media, track: track, accent: accent, scrub: $scrub)
          }
          if track.player.supportsTransportCommands {
            PlaybackButtons(media: media, tint: accent, large: true)
          } else {
            ActionButton(
              title: "Open \(track.player.rawValue)", icon: "arrow.up.right", tint: accent
            ) {
              media.focusSource()
            }
          }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 10)
      }

      if workspace.floatingLyricsVisible {
        VStack(spacing: 0) {
          Divider().padding(.horizontal, 15)
          lyrics
        }
        .frame(maxHeight: .infinity)
        .transition(motion == nil ? .identity : .opacity)
      }
    }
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
    .onChange(of: workspace.floatingPlayerPresentation) { _, presentation in
      onPresentationChanged(presentation)
    }
    .onExitCommand { workspace.floatingPlayerVisible = false }
  }

  private var header: some View {
    HStack(spacing: 9) {
      draggableTrackDetails
      GlyphButton(
        icon: workspace.floatingLyricsVisible ? "quote.bubble.fill" : "quote.bubble",
        title: workspace.floatingLyricsVisible ? "Hide floating lyrics" : "Show floating lyrics",
        size: 26
      ) {
        follow = true
        withAnimation(motion) { workspace.floatingLyricsVisible.toggle() }
      }
      .accessibilityAddTraits(workspace.floatingLyricsVisible ? .isSelected : [])
      GlyphButton(icon: "xmark", title: "Close floating player", size: 23) {
        workspace.floatingPlayerVisible = false
      }
    }
  }

  @ViewBuilder private var draggableTrackDetails: some View {
    if #available(macOS 15, *) {
      trackDetails.contentShape(Rectangle()).gesture(WindowDragGesture())
    } else {
      trackDetails
    }
  }

  private var trackDetails: some View {
    HStack(spacing: 9) {
      ZStack {
        PlayerArt(artwork: media.artwork ?? media.favicon, tint: accent, size: 39)
          .id(media.artwork != nil)
          .transition(motion == nil ? .identity : .opacity)
      }
      .animation(motion, value: media.artwork != nil)
      VStack(alignment: .leading, spacing: 2) {
        Text(media.track?.title ?? "Nothing playing")
          .font(.system(size: 13, weight: .semibold)).lineLimit(1)
        Text(subtitle).font(.system(size: 11)).foregroundStyle(Ink.secondary).lineLimit(1)
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  private var subtitle: String {
    if let message = media.message { return message }
    guard let track = media.track else {
      return media.isSwitchingSource ? "Connecting…" : "Start a track in a connected player"
    }
    return track.artist.isEmpty ? track.siteName ?? track.player.rawValue : track.artist
  }

  private var lyrics: some View {
    VStack(spacing: 0) {
      if media.track != nil {
        MediaLyricsActions(media: media, accent: accent, follow: $follow)
          .frame(maxWidth: .infinity, alignment: .trailing)
          .padding(.horizontal, 14)
          .padding(.top, 4)
      }
      MediaLyricsContent(
        media: media, style: .floating, accent: accent, scrub: scrub, follow: $follow
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      if let error = media.lyricController.importError {
        Label(error, systemImage: "exclamationmark.circle")
          .font(.system(size: 10)).foregroundStyle(Ink.secondary).lineLimit(1).help(error)
          .padding(.horizontal, 14)
      }
    }
    .padding(.bottom, 8)
  }

}

struct PlayerGlassBackdrop: View {
  let finish: Surface
  let theme: AlbumTheme?
  let motion: Animation?
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.notchWindowGlassEnabled) private var windowGlassEnabled

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 23)
    return ZStack {
      if reduceTransparency || contrast == .increased || !windowGlassEnabled {
        shape.fill(Color(red: 0.09, green: 0.10, blue: 0.12))
      } else if #available(macOS 26, *) {
        let smoked = finish == .smoked
        Color.clear.glassEffect(.regular.tint(.black.opacity(smoked ? 0.68 : 0.36)), in: shape)
      } else {
        WindowBackdropBlur(isDark: true, finish: finish).clipShape(shape)
        shape.fill(.black.opacity(finish == .smoked ? 0.46 : 0.24))
      }
      if !reduceTransparency, contrast != .increased, let theme {
        AlbumHalo(theme: theme)
          .clipShape(shape)
          .id(theme.primary.hex + theme.secondary.hex)
          .transition(.opacity)
      }
      shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
    }
    .animation(motion, value: theme)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
