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

  @ViewBuilder private var content: some View {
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
          lines: lines, track: track, scrub: scrub, accent: accent, focused: focused,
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
        .font(.system(size: focused ? 20 : 14, weight: .medium))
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
    TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !track.playing || scrub != nil)) {
      context in
      let elapsed = scrub ?? track.elapsed(at: context.date)
      let active = Lyrics.activeIndex(in: lines, at: elapsed)
      GeometryReader { viewport in
        pauseOnScroll(
          ScrollView {
            LazyVStack(spacing: 3) {
              ForEach(lines.indices, id: \.self) { index in
                lyricRow(index, active: index == active, elapsed: elapsed)
              }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 2)
            .padding(.vertical, viewport.size.height / 2)
          }
          .scrollPosition(id: $scrollIndex, anchor: .center)
        )
        .scrollIndicators(follow ? .hidden : .visible)
        .mask {
          if follow && contrast != .increased {
            LinearGradient(
              stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: 0.09),
                .init(color: .black, location: 0.91), .init(color: .clear, location: 1),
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

  private func lyricRow(_ index: Int, active: Bool, elapsed: Double) -> some View {
    let line = lines[index]
    return Button {
      follow = true
      seek(line.time)
      center(on: index)
      feedback(.selection)
    } label: {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Group {
          if active {
            PlaybackWave(
              track: track, theme: nil, fallback: accent, meter: meter,
              reactive: reactiveWave, paused: scrub != nil)
          } else {
            Color.clear
          }
        }
        .frame(width: 12, height: 9)
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.bottom] - 1 }
        .accessibilityHidden(true)
        lyricLabel(line, active: active, elapsed: elapsed)
          .font(.system(size: 15, weight: .semibold))
          .lineSpacing(3)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.horizontal, 7)
      .padding(.vertical, 8)
      .frame(minHeight: 35)
      .background(
        active ? accent.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 8)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(SurfaceButton(accent: accent, radius: 8, restingGlass: false))
    .accessibilityLabel(line.text)
    .accessibilityAddTraits(active ? .isSelected : [])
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
