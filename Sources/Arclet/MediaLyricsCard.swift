import SwiftUI

struct MediaLyricsCard: View {
  let workspace: Workspace
  let accent: Color
  let scrub: Double?
  let focused: Bool
  @ViewState private var follow = true

  private var media: MediaController { workspace.media }
  private var lyrics: LyricsController { media.lyricController }

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      toolbar
      MediaLyricsContent(
        media: media, style: focused ? .focused : .split, accent: accent, scrub: scrub,
        follow: $follow
      )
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
      MediaLyricsActions(media: media, accent: accent, follow: $follow)
      GlyphButton(
        icon: focused ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
        title: focused ? "Return to split lyrics" : "Expand lyrics to fill Arclet",
        color: accent, size: 24, animatesIcon: true
      ) { workspace.mediaPresentation = focused ? .split : .focused }
      GlyphButton(icon: "xmark", title: "Close lyrics", size: 23) {
        workspace.mediaPresentation = .player
      }
    }
    .frame(height: 25)
  }

  @ViewBuilder private var status: some View {
    switch lyrics.state {
    case .synced(_, let source):
      if media.track?.playbackRate == nil {
        caption("Playback timing unavailable · \(source.rawValue)", icon: "clock")
      } else if scrub != nil {
        caption("Seek preview · \(source.rawValue)", icon: "waveform")
      } else {
        caption(
          "\(follow ? "Following playback" : "Browsing lyrics") · \(source.rawValue)",
          icon: follow ? "waveform" : "text.alignleft")
      }
    case .plain(_, let source):
      caption("Text lyrics · \(source.rawValue)", icon: "text.alignleft")
    default:
      Color.clear.accessibilityHidden(true)
    }
  }

  private func caption(_ title: String, icon: String) -> some View {
    Label(title, systemImage: icon)
      .font(.system(size: 10, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
  }
}

struct MediaLyricsActions: View {
  let media: MediaController
  let accent: Color
  @Binding var follow: Bool

  private var lyrics: LyricsController { media.lyricController }

  var body: some View {
    HStack(spacing: 4) {
      if case .synced = lyrics.state, media.track?.playbackRate != nil {
        GlyphButton(
          icon: follow ? "location.fill" : "location",
          title: follow ? "Pause following lyrics" : "Follow playback",
          color: follow ? accent : Ink.secondary, size: 23
        ) { follow.toggle() }
      }
      GlyphButton(icon: "arrow.clockwise", title: "Find lyrics now", size: 23) { lyrics.retry() }
        .disabled(media.track == nil || lyrics.state == .loading)
      if lyrics.importing {
        ProgressView().controlSize(.small).frame(width: 23).accessibilityLabel("Importing lyrics")
      } else {
        GlyphButton(icon: "square.and.arrow.down", title: "Import LRC lyrics", size: 23) {
          lyrics.chooseFile()
        }.disabled(media.track == nil)
      }
    }
  }
}

struct MediaLyricsContent: View {
  let media: MediaController
  let style: SyncedLyricsView.Style
  let accent: Color
  let scrub: Double?
  @Binding var follow: Bool

  private var lyrics: LyricsController { media.lyricController }

  @ViewBuilder var body: some View {
    switch lyrics.state {
    case .idle:
      EmptyPane(
        icon: "music.note.list", title: "Waiting for playback",
        detail: "Play a track in a connected player.")
    case .loading:
      VStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("Finding lyrics…").font(.system(size: 11)).foregroundStyle(Ink.secondary)
      }
    case .synced(let lines, _):
      if let track = media.track, track.playbackRate != nil {
        SyncedLyricsView(
          lines: lines, track: track, scrub: scrub, accent: accent, style: style,
          follow: $follow
        ) {
          if media.track?.signature == track.signature { media.action(.seek($0)) }
        }
        .id(track.signature)
      } else {
        lyricText(lines.map(\.text).joined(separator: "\n"))
      }
    case .plain(let text, _):
      lyricText(text)
    case .instrumental:
      EmptyPane(icon: "waveform", title: "Instrumental track", detail: "")
    case .unavailable:
      EmptyPane(
        icon: "quote.bubble", title: lyrics.automatic ? "No matching lyrics" : "Auto-lookup is off",
        detail: lyrics.automatic
          ? "Try another track or import an LRC file."
          : "Use Find lyrics now or import an LRC file.")
    case .offline:
      EmptyPane(
        icon: "wifi.slash", title: "Lyrics lookup unavailable",
        detail: "Try again or import an LRC file for this track.")
    }
  }

  private func lyricText(_ text: String) -> some View {
    ScrollView {
      Text(text)
        .font(.system(size: style == .split ? 14 : 20, weight: .medium))
        .lineSpacing(6)
        .multilineTextAlignment(focused ? .center : .leading)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: focused ? .center : .leading)
        .padding(8)
    }
  }

  @ViewBuilder private var status: some View {
    switch lyrics.state {
    case .synced(_, let source):
      if media.track?.playbackRate == nil {
        caption("Playback timing unavailable · \(source.rawValue)", icon: "clock")
      } else if scrub != nil {
        caption("Seek preview · \(source.rawValue)", icon: "waveform")
      } else {
        caption(
          "\(follow ? "Following playback" : "Browsing lyrics") · \(source.rawValue)",
          icon: follow ? "waveform" : "text.alignleft")
      }
    case .plain(_, let source):
      caption("Text lyrics · \(source.rawValue)", icon: "text.alignleft")
    default:
      Color.clear.accessibilityHidden(true)
    }
  }

  private func caption(_ title: String, icon: String) -> some View {
    Label(title, systemImage: icon)
      .font(.system(size: 10, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
  }
}

struct SyncedLyricsView: View {
  let lines: [LyricLine]
  let track: Track
  let scrub: Double?
  let accent: Color
  let focused: Bool
  @Binding var follow: Bool
  let seek: (Double) -> Void
  @ViewState private var scrollIndex: Int?
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.notchFeedback) private var feedback

  init(
    lines: [LyricLine], track: Track, scrub: Double?, accent: Color, focused: Bool,
    follow: Binding<Bool>, seek: @escaping (Double) -> Void
  ) {
    self.lines = lines
    self.track = track
    self.scrub = scrub
    self.accent = accent
    self.focused = focused
    self.seek = seek
    _follow = follow
    let initialTime = scrub ?? track.elapsed(at: Date())
    _scrollIndex = ViewState(initialValue: Lyrics.activeIndex(in: lines, at: initialTime) ?? 0)
  }

  private var motion: Animation? {
    reducedMotion || systemReducedMotion || scrub != nil ? nil : .spring(NotchMotion.pill)
  }

  var body: some View {
    let now = Date()
    let dates = scrub == nil ? Lyrics.transitionDates(in: lines, for: track, after: now) : []
    TimelineView(.explicit([now] + dates)) { context in
      let elapsed = scrub ?? track.elapsed(at: max(context.date, now))
      let active = Lyrics.activeIndex(in: lines, at: elapsed)
      GeometryReader { viewport in
        pauseOnScroll(
          ScrollView {
            LazyVStack(spacing: focused ? 7 : 3) {
              ForEach(lines.indices, id: \.self) { index in
                lyricRow(index, active: active, elapsed: elapsed)
              }
            }
            .scrollTargetLayout()
            .padding(.horizontal, focused ? 18 : 5)
            .padding(.vertical, viewport.size.height / 2)
          }
          .scrollPosition(id: $scrollIndex, anchor: .center)
        )
        .scrollIndicators(follow ? .hidden : .visible)
        .mask {
          if follow && contrast != .increased {
            LinearGradient(
              stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                .init(color: .black, location: 0.86), .init(color: .clear, location: 1),
              ], startPoint: .top, endPoint: .bottom)
          } else {
            Rectangle()
          }
        }
        .onChange(of: active) {
          if follow { center(on: active ?? 0) }
        }
        .onChange(of: follow) {
          if follow { center(on: active ?? 0) }
        }
      }
    }
  }

  private func center(on index: Int) {
    withAnimation(motion) { scrollIndex = index }
  }

  @ViewBuilder private func pauseOnScroll(_ view: some View) -> some View {
    if #available(macOS 15, *) {
      view.onScrollPhaseChange { _, phase in
        if phase == .interacting && follow { follow = false }
      }
    } else {
      view
    }
  }

  private func lyricRow(_ index: Int, active: Int?, elapsed: Double) -> some View {
    let line = lines[index]
    let selected = index == active
    let emphasis =
      if contrast == .increased || !follow || selected {
        1.0
      } else {
        abs(index - (active ?? 0)) <= 1 ? 0.84 : 0.64
      }
    return Button {
      follow = true
      seek(line.time)
      center(on: index)
      feedback(.selection)
    } label: {
      lyricLabel(line, active: selected, elapsed: elapsed)
        .font(.system(size: focused ? 23 : 16, weight: .semibold))
        .lineSpacing(3)
        .multilineTextAlignment(.center)
        .opacity(emphasis)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 7)
        .padding(.vertical, focused ? 7 : 6)
        .frame(minHeight: 32)
        .background(
          selected ? accent.opacity(focused ? 0.075 : 0.11) : Color.clear,
          in: RoundedRectangle(cornerRadius: focused ? 13 : 8)
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(SurfaceButton(accent: accent, radius: 8, restingGlass: false))
    .accessibilityLabel(line.text)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityHint("Seek to this lyric")
  }

  private func lyricLabel(_ line: LyricLine, active: Bool, elapsed: Double) -> Text {
    guard active, !line.segments.isEmpty else {
      return Text(line.text).foregroundStyle(active ? Ink.text : Ink.secondary)
    }
    let current = line.segments.lastIndex {
      $0.time.map { $0 <= elapsed + Lyrics.timeTolerance } ?? false
    }
    var text = AttributedString()
    for (index, segment) in line.segments.enumerated() {
      var part = AttributedString(segment.text)
      if index == current {
        part.foregroundColor = accent
        part.swiftUI.underlineStyle = .single
      } else {
        part.foregroundColor =
          index < (current ?? 0) || segment.time == nil ? Ink.text : Ink.secondary
      }
      text += part
    }
    return Text(text)
  }
}
