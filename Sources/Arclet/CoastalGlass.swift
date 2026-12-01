import AppKit
import SwiftUI

extension Accent {
  func color(for appearance: ColorScheme) -> Color {
    guard appearance == .light else { return color }
    switch self {
    case .silver: return Color(red: 0.10, green: 0.34, blue: 0.31)
    case .pearl: return Color(red: 0.26, green: 0.37, blue: 0.23)
    case .frost: return Color(red: 0.11, green: 0.31, blue: 0.47)
    case .slate: return Color(red: 0.18, green: 0.31, blue: 0.39)
    case .amber: return Color(red: 0.56, green: 0.34, blue: 0.08)
    case .sage: return Color(red: 0.12, green: 0.40, blue: 0.28)
    }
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
          if let tint { shape.fill(tint.opacity(0.12)) }
          shape.strokeBorder(
            LinearGradient(
              colors: [Color.white.opacity(0.68), Color.white.opacity(0.14)],
              startPoint: .topLeading, endPoint: .bottomTrailing
            )
          )
        }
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
