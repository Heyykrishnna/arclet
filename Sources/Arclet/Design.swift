import AppKit
import SwiftUI

typealias ViewState<Value> = SwiftUI.State<Value>

extension Accent {
  var color: Color {
    switch self {
    case .silver: Color(white: 0.89)
    case .pearl: Color(red: 0.98, green: 0.95, blue: 0.91)
    case .frost: Color(red: 0.83, green: 0.90, blue: 1)
    case .slate: Color(red: 0.77, green: 0.80, blue: 0.86)
    case .amber: Color(red: 0.98, green: 0.81, blue: 0.49)
    case .sage: Color(red: 0.67, green: 0.87, blue: 0.76)
    }
  }
}

enum Ink {
  static let text = adaptive(
    light: NSColor(srgbRed: 0.08, green: 0.10, blue: 0.13, alpha: 1),
    dark: NSColor(white: 0.96, alpha: 1))
  static let secondary = adaptive(
    light: NSColor(srgbRed: 0.27, green: 0.31, blue: 0.36, alpha: 1),
    dark: NSColor(srgbRed: 0.68, green: 0.71, blue: 0.76, alpha: 1))
  static let line = adaptive(
    light: NSColor(srgbRed: 0.08, green: 0.12, blue: 0.18, alpha: 0.12),
    dark: NSColor(white: 1, alpha: 0.11))
  static let card = adaptive(
    light: NSColor(white: 1, alpha: 0.44),
    dark: NSColor(white: 1, alpha: 0.055))
  static let field = adaptive(
    light: NSColor(white: 1, alpha: 0.56),
    dark: NSColor(white: 0, alpha: 0.28))
  static let popover = adaptive(
    light: NSColor(srgbRed: 0.94, green: 0.96, blue: 0.98, alpha: 1),
    dark: NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 1))

  private static func adaptive(light: NSColor, dark: NSColor) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
      })
  }
}

struct ArcMark: Shape {
  func path(in rect: CGRect) -> Path {
    let unit = min(rect.width, rect.height) / 20
    let x = rect.midX - 10 * unit
    let y = rect.midY - 10 * unit
    func point(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: x + a * unit, y: y + b * unit) }
    var p = Path()
    p.move(to: point(2, 15))
    p.addQuadCurve(to: point(7, 6), control: point(4.7, 6))
    p.addQuadCurve(to: point(13, 11), control: point(9.5, 6))
    p.addQuadCurve(to: point(18, 5), control: point(15.7, 11))
    return p
  }
}

struct ShellShape: Shape {
  var hardware: Bool
  var progress: CGFloat

  func path(in rect: CGRect) -> Path {
    if !hardware {
      return RoundedRectangle(cornerRadius: 15 + 7 * progress, style: .continuous).path(in: rect)
    }
    let top: CGFloat = 7 + 5 * progress
    let bottom: CGFloat = 12 + 12 * progress
    let w = rect.width
    let h = rect.height
    var path = Path()
    path.move(to: .zero)
    path.addLine(to: CGPoint(x: w, y: 0))
    path.addQuadCurve(to: CGPoint(x: w - top, y: top), control: CGPoint(x: w - top, y: 0))
    path.addLine(to: CGPoint(x: w - top, y: h - bottom))
    path.addQuadCurve(to: CGPoint(x: w - top - bottom, y: h), control: CGPoint(x: w - top, y: h))
    path.addLine(to: CGPoint(x: top + bottom, y: h))
    path.addQuadCurve(to: CGPoint(x: top, y: h - bottom), control: CGPoint(x: top, y: h))
    path.addLine(to: CGPoint(x: top, y: top))
    path.addQuadCurve(to: .zero, control: CGPoint(x: top, y: 0))
    return path
  }
}

struct Card<Content: View>: View {
  var tint: Color = .clear
  var padding: CGFloat = 13
  var albumTheme: AlbumTheme?
  var playing = false
  @ViewBuilder var content: Content
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.notchWindowGlassEnabled) private var effectsEnabled
  @Environment(\.notchGlassFinish) private var finish

  var body: some View {
    content.padding(padding)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let light = scheme == .light
        ZStack {
          if effectsEnabled && !reduceTransparency {
            shape.fill(.ultraThinMaterial)
          }
          shape.fill(
            LinearGradient(
              colors: light
                ? [
                  Color.white.opacity(0.62),
                  Color(red: 0.93, green: 0.96, blue: 0.99).opacity(0.30),
                ]
                : [Color.white.opacity(0.088), Color.white.opacity(0.022)],
              startPoint: .topLeading, endPoint: .bottomTrailing
            )
          )
          shape.fill(tint.opacity(light ? 0.032 : 0.028))
          if let albumTheme {
            AlbumHalo(theme: albumTheme, playing: playing)
          }
          if finish == .smoked {
            shape.fill(Color.black.opacity(light ? 0.055 : 0.24))
          }
          shape.strokeBorder(
            LinearGradient(
              stops: light
                ? [
                  .init(color: Color.white.opacity(0.92), location: 0),
                  .init(
                    color: Color(red: 0.72, green: 0.85, blue: 0.98).opacity(0.42),
                    location: 0.48),
                  .init(color: Color.white.opacity(0.36), location: 1),
                ]
                : [
                  .init(color: Color.white.opacity(0.24), location: 0),
                  .init(
                    color: Color(red: 0.68, green: 0.80, blue: 0.96).opacity(0.08),
                    location: 0.50),
                  .init(color: Color.white.opacity(0.11), location: 1),
                ],
              startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            lineWidth: 1
          )
        }
        .shadow(
          color: light
            ? Color(red: 0.08, green: 0.14, blue: 0.24).opacity(0.10)
            : Color.black.opacity(0.28),
          radius: 10, x: 0, y: 5
        )
        .shadow(
          color: light ? Color.black.opacity(0.04) : Color.black.opacity(0.16),
          radius: 2, x: 0, y: 1)
      }
  }
}

struct GlyphButton: View {
  let icon: String
  let title: String
  var color = Ink.secondary
  var size: CGFloat = 27
  var animatesIcon = false
  var restingGlass = false
  let action: () -> Void
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  var body: some View {
    let animate = animatesIcon && !systemReducedMotion && !reducedMotion
    Button {
      action()
      feedback(.control)
    } label: {
      Image(systemName: icon)
        .font(.system(size: min(size * 0.48, 17), weight: .semibold))
        .contentTransition(animate ? .symbolEffect(.replace) : .identity)
        .animation(animate ? .easeOut(duration: 0.14) : nil, value: icon)
        .frame(width: size, height: size)
        .foregroundStyle(color)
        .contentShape(Rectangle())
    }
    .buttonStyle(
      SurfaceButton(accent: color, radius: max(7, size * 0.34), restingGlass: restingGlass)
    )
    .accessibilityLabel(title)
    .help(title)
  }
}

struct SurfaceButton: ButtonStyle {
  var selected = false
  var accent = Ink.text
  var radius: CGFloat = 8
  var restingGlass = true

  nonisolated static func hoverScale(for length: CGFloat) -> CGFloat {
    length > 0 ? min(1.03, 1 + 3.0 / length) : 1.03
  }

  func makeBody(configuration: Configuration) -> some View {
    SurfaceButtonBody(
      configuration: configuration, selected: selected, accent: accent, radius: radius,
      restingGlass: restingGlass)
  }

  private struct SurfaceButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let selected: Bool
    let accent: Color
    let radius: CGFloat
    let restingGlass: Bool
    @ViewState private var hover = false
    @ViewState private var buttonSize: CGSize = .zero
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
    @Environment(\.notchReducedMotion) private var reducedMotion

    private var pressed: Bool { enabled && configuration.isPressed }
    private var strength: Double { pressed ? 0.17 : selected ? 0.11 : hover && enabled ? 0.055 : 0 }

    var body: some View {
      let motionAllowed = !reducedMotion && !systemReducedMotion
      let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
      let hoverScaleX = SurfaceButton.hoverScale(for: buttonSize.width)
      let hoverScaleY = SurfaceButton.hoverScale(for: buttonSize.height)
      configuration.label
        .background {
          ZStack {
            GlassControlChrome(
              shape: shape, tint: accent, strength: strength,
              visibility: restingGlass ? 1 : pressed || selected || hover && enabled ? 0.68 : 0
            )
            GeometryReader { proxy in
              Color.clear
                .onAppear {
                  if buttonSize != proxy.size { buttonSize = proxy.size }
                }
                .onChange(of: proxy.size) { _, newSize in
                  if buttonSize != newSize { buttonSize = newSize }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
          }
        }
        .overlay {
          if pressed {
            shape.fill(
              RadialGradient(
                colors: [.white.opacity(0.25), .clear], center: .center,
                startRadius: 0, endRadius: 34)
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
          }
        }
        .scaleEffect(
          x: motionAllowed ? (pressed ? 0.93 : hover && enabled ? hoverScaleX : 1) : 1,
          y: motionAllowed ? (pressed ? 0.93 : hover && enabled ? hoverScaleY : 1) : 1
        )
        .opacity(enabled ? 1 : 0.46)
        .animation(motionAllowed ? .spring(NotchMotion.control) : nil, value: pressed)
        .animation(motionAllowed ? .spring(NotchMotion.micro) : nil, value: hover)
        .onHover { hover = $0 }
    }
  }
}

struct EmptyPane: View {
  let icon: String
  let title: String
  let detail: String

  var body: some View {
    VStack(spacing: 6) {
      Image(systemName: icon).font(.system(size: 21, weight: .light)).foregroundStyle(Ink.secondary)
      Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text)
      if !detail.isEmpty {
        Text(detail).font(.system(size: 11)).foregroundStyle(Ink.secondary).multilineTextAlignment(
          .center)
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(6)
  }
}

struct PlayerArt: View {
  let artwork: NSImage?
  var badge: NSImage? = nil
  let tint: Color
  let size: CGFloat

  var body: some View {
    Group {
      if let artwork {
        Image(nsImage: artwork).resizable().scaledToFill()
      } else {
        ZStack {
          LinearGradient(
            colors: [tint.opacity(0.20), tint.opacity(0.025)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
          Image(systemName: "waveform")
            .font(.system(size: size * 0.45, weight: .light))
            .foregroundStyle(tint)
        }
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: max(4, size * 0.18), style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: max(4, size * 0.18), style: .continuous)
        .strokeBorder(.white.opacity(size >= 40 ? 0.50 : 0.20))
    }
    .overlay(alignment: .bottomTrailing) {
      if let badge {
        let badgeSize = max(9, min(22, size * 0.30))
        Image(nsImage: badge)
          .resizable()
          .interpolation(.high)
          .scaledToFit()
          .frame(width: badgeSize - 3, height: badgeSize - 3)
          .padding(1.5)
          .background(
            .black.opacity(0.68),
            in: RoundedRectangle(cornerRadius: max(3, badgeSize * 0.28))
          )
          .overlay {
            RoundedRectangle(cornerRadius: max(3, badgeSize * 0.28))
              .strokeBorder(.white.opacity(0.42), lineWidth: 0.7)
          }
          .offset(x: size >= 40 ? 3 : 2, y: size >= 40 ? 3 : 2)
      }
    }
    .shadow(color: size >= 40 ? tint.opacity(0.36) : .clear, radius: 13, x: 0, y: 5)
    .shadow(color: size >= 40 ? .black.opacity(0.34) : .clear, radius: 6, x: 0, y: 4)
    .animation(.spring(NotchMotion.page), value: artwork)
    .accessibilityHidden(true)
  }
}

struct PlaybackButtons: View {
  let media: MediaController
  let tint: Color
  var large = false
  var permitsAction: () -> Bool = { true }

  var body: some View {
    HStack(spacing: large ? 12 : 4) {
      GlyphButton(icon: "backward.end.fill", title: "Previous track", size: large ? 34 : 24) {
        if permitsAction() { media.action(.previous) }
      }
      .disabled(!media.canSkipTracks)
      GlyphButton(
        icon: media.track?.playing == true ? "pause.fill" : "play.fill",
        title: media.track?.playing == true ? "Pause" : "Play",
        color: tint, size: large ? 40 : 28, animatesIcon: true
      ) {
        if permitsAction() { media.togglePlayback() }
      }
      .background(tint.opacity(0.14), in: Circle())
      GlyphButton(icon: "forward.end.fill", title: "Next track", size: large ? 34 : 24) {
        if permitsAction() { media.action(.next) }
      }
      .disabled(!media.canSkipTracks)
    }.disabled(media.track == nil)
  }
}
