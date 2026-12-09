import SwiftUI

struct TimedLyricText: View {
  let line: LyricLine
  let track: Track
  let elapsed: Double
  let animates: Bool
  var advances = true
  @Environment(\.colorSchemeContrast) private var contrast

  private var unsungOpacity: Double { contrast == .increased ? 0.8 : 0.54 }

  var body: some View {
    if line.segments.isEmpty {
      Text(line.text).foregroundStyle(Ink.text)
    } else if #available(macOS 15, *) {
      let text = karaokeText
      let revealing =
        advances && animates && track.playing && (track.playbackRate ?? 0) > 0
        && (track.duration <= 0 || elapsed + Lyrics.timeTolerance < track.duration)
        && line.segments.contains { segment in
          guard let start = segment.time, let end = segment.revealEnd else { return false }
          let time = elapsed + Lyrics.timeTolerance
          return start <= time && time < end
        }
      TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !revealing)) { context in
        let time = revealing ? max(elapsed, track.elapsed(at: context.date)) : elapsed
        text
          .foregroundStyle(Ink.text)
          .textRenderer(
            LyricRevealRenderer(elapsed: time, animates: animates, unsungOpacity: unsungOpacity))
      }
    } else {
      Text(steppedText)
    }
  }

  private var steppedText: AttributedString {
    var result = AttributedString()
    for segment in line.segments {
      var part = AttributedString(segment.text)
      part.foregroundColor = Ink.text.opacity(hasStarted(segment, at: elapsed) ? 1 : unsungOpacity)
      result += part
    }
    return result
  }

  private func hasStarted(_ segment: LyricSegment, at time: Double) -> Bool {
    segment.time.map { $0 <= time + Lyrics.timeTolerance } ?? true
  }

  @available(macOS 15, *)
  private var karaokeText: Text {
    line.segments.reduce(Text("")) { text, segment in
      text + Text(segment.text).customAttribute(LyricReveal(segment: segment))
    }
  }
}

@available(macOS 15, *)
private struct LyricReveal: TextAttribute {
  let segment: LyricSegment
}

@available(macOS 15, *)
private struct LyricRevealRenderer: TextRenderer {
  let elapsed: Double
  let animates: Bool
  let unsungOpacity: Double

  func draw(layout: Text.Layout, in context: inout GraphicsContext) {
    for line in layout {
      for run in line {
        let progress =
          run[LyricReveal.self].map { reveal in
            let segment = reveal.segment
            if animates { return segment.revealProgress(at: elapsed) }
            return segment.time.map { $0 <= elapsed + Lyrics.timeTolerance ? 1.0 : 0.0 } ?? 1
          } ?? 1
        guard progress < 1 else {
          context.draw(run)
          continue
        }

        var muted = context
        muted.opacity *= unsungOpacity
        muted.draw(run)
        guard progress > 0 else { continue }

        let bounds = run.typographicBounds.rect
        let edge = bounds.width * progress
        let rtl = run.layoutDirection == .rightToLeft
        let clip = CGRect(
          x: rtl ? bounds.maxX - edge : bounds.minX - 2,
          y: bounds.minY - 4, width: edge + 2, height: bounds.height + 8)
        var bright = context
        bright.clip(to: Path(clip))
        bright.draw(run)
      }
    }
  }
}

struct LyricTimeline<Content: View>: View {
  let lines: [LyricLine]
  let track: Track
  var scrub: Double? = nil
  @ViewBuilder let content: (Double, Int?) -> Content

  var body: some View {
    let now = Date()
    let dates = scrub == nil ? Lyrics.transitionDates(in: lines, for: track, after: now) : []
    TimelineView(.explicit([now] + dates)) { context in
      let elapsed = scrub ?? track.elapsed(at: max(context.date, Date()))
      content(elapsed, Lyrics.activeIndex(in: lines, at: elapsed))
    }
  }
}

struct CompactLyricsRow: View {
  let track: Track
  let lines: [LyricLine]
  let motionEnabled: Bool

  var body: some View {
    LyricTimeline(lines: lines, track: track) { elapsed, active in
      HStack(spacing: 7) {
        Image(systemName: "quote.bubble")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(.white.opacity(0.68))
          .accessibilityHidden(true)
        ZStack(alignment: .leading) {
          if let active {
            TimedLyricText(
              line: lines[active], track: track, elapsed: elapsed, animates: motionEnabled
            )
            .id(lines[active].id)
            .transition(motionEnabled ? .opacity : .identity)
          } else {
            Text("Lyrics start soon").foregroundStyle(.white.opacity(0.74))
          }
        }
        .font(.system(size: 11, weight: .semibold))
        .lineLimit(1)
        .animation(motionEnabled ? .easeInOut(duration: 0.18) : nil, value: active)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 14)
      .frame(height: PanelLayout.noticeHeight)
    }
  }
}
