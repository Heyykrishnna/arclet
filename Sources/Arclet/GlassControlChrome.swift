import SwiftUI

struct GlassControlChrome<SurfaceShape: InsettableShape>: View {
  let shape: SurfaceShape
  var tint = Color.clear
  var strength = 0.0
  var visibility = 1.0
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceTransparency) private var reducedTransparency

  var body: some View {
    let light = scheme == .light
    ZStack {
      if reducedTransparency { shape.fill(Ink.popover) }
      shape.fill(
        LinearGradient(
          colors: light
            ? [.white.opacity(0.58), .white.opacity(0.20)]
            : [.white.opacity(0.13), .white.opacity(0.04)],
          startPoint: .topLeading, endPoint: .bottomTrailing
        )
      )
      shape.fill(tint.opacity(strength))
      shape.strokeBorder(Ink.line.opacity(contrast == .increased ? 1 : 0.72))
      shape.strokeBorder(
        LinearGradient(
          colors: [
            .white.opacity(light ? 0.82 : 0.27), .clear, .white.opacity(light ? 0.42 : 0.10),
          ],
          startPoint: .topLeading, endPoint: .bottomTrailing
        )
      )
    }
    .opacity(visibility)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

private struct ActionDropletStyle: ButtonStyle {
  let icon: String
  let tint: Color
  let pending: Bool

  func makeBody(configuration: Configuration) -> some View {
    ActionDropletBody(configuration: configuration, icon: icon, tint: tint, pending: pending)
  }

  private struct ActionDropletBody: View {
    let configuration: ButtonStyle.Configuration
    let icon: String
    let tint: Color
    let pending: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
    @Environment(\.notchReducedMotion) private var reducedMotion

    var body: some View {
      let pressed = enabled && configuration.isPressed
      let merged = pressed || pending
      let motion =
        reducedMotion || systemReducedMotion ? nil : Animation.spring(NotchMotion.control)
      HStack(spacing: 3) {
        configuration.label
          .padding(.horizontal, 10)
