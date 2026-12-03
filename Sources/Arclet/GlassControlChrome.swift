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
      shape.strokeBorder(Ink.line.opacity(contrast == .increased ? 1 : 0.48))
      shape.strokeBorder(
        LinearGradient(
          colors: [
            .white.opacity(light ? 0.72 : 0.20), .clear, .white.opacity(light ? 0.34 : 0.08),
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
    @ViewState private var hover = false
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
          .frame(height: 28)
          .background {
            GlassControlChrome(shape: Capsule(), tint: tint, strength: pressed ? 0.24 : 0.13)
          }
          .liquidFinish(in: Capsule(), tint: tint.opacity(0.24))
          .scaleEffect(x: motion != nil && pressed ? 1.025 : 1, y: 1, anchor: .trailing)
        Group {
          if pending {
            ProgressView().controlSize(.mini)
          } else {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
          }
        }
        .frame(width: 23, height: 23)
        .background {
          GlassControlChrome(shape: Capsule(), tint: tint, strength: pressed ? 0.24 : 0.13)
        }
        .liquidFinish(in: Capsule(), tint: tint.opacity(0.20), clear: true)
        .scaleEffect(x: motion != nil && merged ? 1.19 : 1, y: motion != nil && pressed ? 0.90 : 1)
        .offset(x: motion != nil && merged ? -5 : hover && !merged && motion != nil ? 1.5 : 0)
        .accessibilityHidden(true)
      }
      .background(alignment: .trailing) {
        Capsule()
          .fill(tint.opacity(0.32))
          .frame(width: 26, height: 13)
          .padding(.trailing, 12)
          .opacity(merged ? 1 : hover ? 0.35 : 0)
      }
      .foregroundStyle(Ink.text)
      .contentShape(Rectangle())
      .scaleEffect(motion != nil && hover && !pressed ? 1.025 : 1)
      .opacity(enabled || pending ? 1 : 0.46)
      .animation(motion, value: merged)
      .animation(motion, value: hover)
      .onHover { hover = $0 }
    }
  }
}

struct ActionButton: View {
  let title: String
  var icon: String? = nil
  var tint: Color? = nil
  var pendingTitle: String? = nil
  let action: () -> Void
  @Environment(\.notchFeedback) private var feedback

  var body: some View {
    if let icon, let tint {
      Button(action: perform) {
        ZStack {
          Text(title).hidden().accessibilityHidden(true)
          Text(pendingTitle ?? title)
        }
        .font(.system(size: 11, weight: .semibold))
        .lineLimit(1)
      }
      .buttonStyle(ActionDropletStyle(icon: icon, tint: tint, pending: pendingTitle != nil))
      .disabled(pendingTitle != nil)
      .accessibilityLabel(pendingTitle ?? title)
    } else {
      Button(action: perform) {
        HStack(spacing: 6) {
          if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)) }
          Text(pendingTitle ?? title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(Ink.text)
        .padding(.horizontal, 11)
        .frame(height: 28)
        .liquidFinish(in: Capsule(), tint: tint?.opacity(0.24))
        .contentShape(Capsule())
      }
      .buttonStyle(SurfaceButton(accent: tint ?? Ink.text, radius: 14, restingGlass: false))
      .disabled(pendingTitle != nil)
    }
  }

  private func perform() {
    feedback(.control)
    action()
  }
}

struct GlassChecklistStyle: ToggleStyle {
  let tint: Color
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
    Button {
      toggle(configuration)
    } label: {
      HStack(spacing: 7) {
        ZStack {
          GlassControlChrome(shape: shape, tint: tint, strength: configuration.isOn ? 0.38 : 0.04)
          Image(systemName: "checkmark")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Ink.text)
            .opacity(configuration.isOn ? 1 : 0)
            .scaleEffect(configuration.isOn || reducedMotion || systemReducedMotion ? 1 : 0.62)
        }
        .frame(width: 17, height: 17)
        .liquidFinish(in: shape, tint: tint.opacity(configuration.isOn ? 0.32 : 0.05), clear: true)
        .animation(
          reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control),
          value: configuration.isOn
        )
        .accessibilityHidden(true)
        configuration.label
        Spacer(minLength: 2)
      }
      .padding(.horizontal, 3)
      .frame(height: 24)
      .contentShape(Rectangle())
    }
    .buttonStyle(SurfaceButton(accent: tint, restingGlass: false))
    .focusable()
    .onKeyPress(.return) {
      toggle(configuration)
      return .handled
    }
    .accessibilityRepresentation {
      Toggle(isOn: configuration.$isOn) { configuration.label }
        .toggleStyle(.checkbox)
    }
  }

  private func toggle(_ configuration: Configuration) {
    configuration.isOn.toggle()
    feedback(.selection)
  }
}
