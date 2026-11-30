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
    }
  }
}

enum Ink {
  static let text = adaptive(
    light: NSColor(srgbRed: 0.07, green: 0.18, blue: 0.20, alpha: 1),
    dark: NSColor(white: 0.96, alpha: 1))
  static let secondary = adaptive(
    light: NSColor(srgbRed: 0.23, green: 0.34, blue: 0.36, alpha: 1),
    dark: NSColor(srgbRed: 0.65, green: 0.67, blue: 0.71, alpha: 1))
  static let line = adaptive(
    light: NSColor(srgbRed: 0.07, green: 0.21, blue: 0.23, alpha: 0.15),
    dark: NSColor(white: 1, alpha: 0.09))
  static let card = adaptive(
    light: NSColor(white: 1, alpha: 0.40),
    dark: NSColor(white: 1, alpha: 0.046))
  static let field = adaptive(
    light: NSColor(white: 1, alpha: 0.50),
    dark: NSColor(white: 0, alpha: 0.27))
  static let popover = adaptive(
    light: NSColor(srgbRed: 0.91, green: 0.97, blue: 0.96, alpha: 1),
    dark: NSColor(white: 0.105, alpha: 1))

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
        let coastal = scheme == .light
        ZStack {
          if coastal && effectsEnabled && !reduceTransparency {
            shape.fill(.ultraThinMaterial)
          }
          shape.fill(
            LinearGradient(
              colors: coastal
                ? [
                  Color.white.opacity(0.58),
                  Color(red: 0.89, green: 0.97, blue: 0.98).opacity(0.30),
                ]
                : [Color.white.opacity(0.076), Color.white.opacity(0.025)],
              startPoint: .topLeading, endPoint: .bottomTrailing
            )
          )
          shape.fill(tint.opacity(0.025))
          if let albumTheme {
            AlbumHalo(theme: albumTheme)
          }
          if finish == .smoked {
            shape.fill(Color.black.opacity(coastal ? 0.05 : 0.24))
          }
          shape.strokeBorder(
            LinearGradient(
              colors: [
                Color.white.opacity(coastal ? 0.84 : 0.15),
                Color.white.opacity(coastal ? 0.30 : 0.055),
              ],
              startPoint: .topLeading, endPoint: .bottomTrailing
            )
          )
        }
        .shadow(
          color: coastal ? Color(red: 0.06, green: 0.30, blue: 0.35).opacity(0.11) : .clear,
          radius: 8, x: 0, y: 4)
      }
  }
}

