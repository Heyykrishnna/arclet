import AppKit
import SwiftUI

extension Accent {
  func color(for appearance: ColorScheme) -> Color {
    guard appearance == .light else { return color }
    switch self {
    case .silver: return Color(red: 0.18, green: 0.25, blue: 0.34)
    case .pearl: return Color(red: 0.31, green: 0.33, blue: 0.25)
    case .frost: return Color(red: 0.10, green: 0.36, blue: 0.58)
    case .slate: return Color(red: 0.22, green: 0.30, blue: 0.42)
    case .amber: return Color(red: 0.58, green: 0.34, blue: 0.08)
    case .sage: return Color(red: 0.14, green: 0.42, blue: 0.31)
    }
  }
}

extension Workspace {
  func accentColor(for appearance: ColorScheme) -> Color {
    guard let customAccent else { return accent.color(for: appearance) }
    let brightness = customAccent.brightness
    if appearance == .light, brightness > 0.34 {
      let scale = 0.34 / brightness
      return Color(
        red: customAccent.red * scale, green: customAccent.green * scale,
        blue: customAccent.blue * scale)
    }
    if appearance == .dark, brightness < 0.56 {
      let mix = (0.56 - brightness) / (1 - brightness)
      return Color(
        red: customAccent.red + (1 - customAccent.red) * mix,
        green: customAccent.green + (1 - customAccent.green) * mix,
        blue: customAccent.blue + (1 - customAccent.blue) * mix)
    }
    return customAccent.color
  }
}

struct CoastalLighting: View {
  @MainActor private static let landscape: NSImage? = {
    guard let url = Bundle.main.url(forResource: "Coastal", withExtension: "jpg") else {
      return nil
    }
    return NSImage(contentsOf: url)
  }()

  let width: CGFloat
  let height: CGFloat
  let reducedTransparency: Bool

  var body: some View {
    ZStack {
      LinearGradient(
        colors: [
          Color(red: 0.69, green: 0.86, blue: 0.77),
          Color(red: 0.67, green: 0.85, blue: 0.87),
          Color(red: 0.65, green: 0.80, blue: 0.92),
        ],
        startPoint: .bottomLeading, endPoint: .topTrailing
      )
      if !reducedTransparency, let artwork = Self.landscape {
        Image(nsImage: artwork)
          .resizable()
          .scaledToFill()
          .frame(width: width, height: height)
          .clipped()
          .opacity(0.83)
      }
      LinearGradient(
        colors: [
          Color.white.opacity(0.47), Color(red: 0.78, green: 0.94, blue: 0.90).opacity(0.18),
          Color(red: 0.73, green: 0.86, blue: 0.97).opacity(0.43),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
      )
    }
    .frame(width: width, height: height)
    .accessibilityHidden(true)
  }
}

struct LiquidFinish<S: InsettableShape>: ViewModifier {
  let shape: S
  var tint: Color?
  var clear = false
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.notchWindowGlassEnabled) private var effectsEnabled
  @Environment(\.notchGlassFinish) private var finish

  @ViewBuilder func body(content: Content) -> some View {
    if #available(macOS 26, *), effectsEnabled, !reduceTransparency {
      content.glassEffect(
        (clear && finish != .smoked ? Glass.clear : .regular).tint(tint).interactive(
          !reducedMotion && !systemReducedMotion),
        in: shape
      )
    } else {
      content.background {
        ZStack {
          if effectsEnabled && !reduceTransparency {
            shape.fill(.regularMaterial)
          } else {
            shape.fill(scheme == .light ? Color(white: 0.96) : Color(white: 0.19))
          }
          if let tint { shape.fill(tint.opacity(0.14)) }
          shape.strokeBorder(
            LinearGradient(
              colors: scheme == .light
                ? [Color.white.opacity(0.84), Color.white.opacity(0.24)]
                : [Color.white.opacity(0.28), Color.white.opacity(0.08)],
              startPoint: .topLeading, endPoint: .bottomTrailing
            )
          )
        }
        .shadow(
          color: Color.black.opacity(scheme == .light ? 0.08 : 0.22),
          radius: 4, x: 0, y: 2)
      }
    }
  }
}

extension View {
  func liquidFinish<S: InsettableShape>(in shape: S, tint: Color? = nil, clear: Bool = false)
    -> some View
  {
    modifier(LiquidFinish(shape: shape, tint: tint, clear: clear))
  }

  @ViewBuilder func liquidGroup() -> some View {
    if #available(macOS 26, *) {
      GlassEffectContainer(spacing: 3) { self }
    } else {
      self
    }
  }
}

private struct NotchGlassFinishKey: EnvironmentKey {
  static let defaultValue = Surface.frosted
}

extension EnvironmentValues {
  var notchGlassFinish: Surface {
    get { self[NotchGlassFinishKey.self] }
    set { self[NotchGlassFinishKey.self] = newValue }
  }
}

private struct NotchSnapshotKey: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  var notchSnapshot: Bool {
    get { self[NotchSnapshotKey.self] }
    set { self[NotchSnapshotKey.self] = newValue }
  }
}
