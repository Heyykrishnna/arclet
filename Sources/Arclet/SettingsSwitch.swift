import SwiftUI

enum SettingsSwitchDrag {
  static let travel: CGFloat = 20
  static let clickTolerance: CGFloat = 4

  static func position(isOn: Bool, horizontal: CGFloat, rightToLeft: Bool) -> CGFloat {
    let start: CGFloat = isOn ? 1 : 0
    let translation = rightToLeft ? -horizontal : horizontal
    return min(1, max(0, start + translation / travel))
  }

  static func selection(isOn: Bool, translation: CGSize, rightToLeft: Bool) -> Bool? {
    let horizontal = abs(translation.width)
    let vertical = abs(translation.height)
    if max(horizontal, vertical) < clickTolerance { return !isOn }
    guard horizontal > vertical else { return nil }
    let progress = position(isOn: isOn, horizontal: translation.width, rightToLeft: rightToLeft)
    return progress == 0.5 ? isOn : progress > 0.5
  }
}

struct SettingsSwitchStyle: ToggleStyle {
  @Environment(\.notchFeedback) private var feedback

  func makeBody(configuration: Configuration) -> some View {
    SettingsSwitchControl(isOn: configuration.$isOn)
      .accessibilityRepresentation {
        Toggle(
          isOn: Binding(
            get: { configuration.isOn },
            set: { next in
              guard next != configuration.isOn else { return }
              configuration.isOn = next
              feedback(.control)
            })
        ) { configuration.label }
        .toggleStyle(.switch)
      }
  }
}

private struct SettingsSwitchControl: View {
  @Binding var isOn: Bool
  @GestureState private var drag: CGSize?
  @ViewState private var lastDetent: Bool?
  @FocusState private var focused: Bool
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.isEnabled) private var enabled
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
  @Environment(\.layoutDirection) private var layoutDirection
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.notchFeedback) private var feedback

  private let tone = Color(red: 0.12, green: 0.40, blue: 0.82)
  private var rightToLeft: Bool { layoutDirection == .rightToLeft }
  private var moves: Bool { !systemReducedMotion && !reducedMotion }
  private var pressing: Bool { enabled && drag != nil }
  private var logicalPosition: CGFloat {
    let movement = drag.flatMap { abs($0.width) > abs($0.height) ? $0.width : nil } ?? 0
    return SettingsSwitchDrag.position(isOn: isOn, horizontal: movement, rightToLeft: rightToLeft)
  }
  private var offset: CGFloat {
    let physicalPosition = rightToLeft ? 1 - logicalPosition : logicalPosition
    return SettingsSwitchDrag.travel * (physicalPosition - 0.5)
  }
  private var engagement: CGFloat { drag == nil ? (isOn ? 1 : 0) : logicalPosition }
  private var travelSpring: Animation? {
    moves && !pressing ? .spring(Spring(mass: 0.8, stiffness: 520, damping: 42)) : nil
  }
  private var pressSpring: Animation? {
    moves ? .spring(Spring(mass: 0.8, stiffness: 600, damping: 42)) : nil
  }

  var body: some View {
    Button {
      change(to: !isOn)
    } label: {
      ZStack {
        track
        thumb
          .offset(x: offset)
          .animation(travelSpring, value: offset)
      }
      .frame(width: 48, height: 28)
      .contentShape(Rectangle())
      .opacity(enabled ? 1 : 0.50)
      .overlay {
        if enabled && focused {
          Capsule().fill(tone)
            .frame(width: 15, height: 2)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(.plain)
    .focusable()
    .focused($focused)
    .focusEffectDisabled()
    .highPriorityGesture(
      DragGesture(minimumDistance: 0)
        .updating($drag) { value, state, transaction in
          guard enabled else { return }
          transaction.animation = nil
          state = value.translation
        }
        .onChanged { value in
          guard enabled, abs(value.translation.width) > abs(value.translation.height),
            abs(value.translation.width) >= SettingsSwitchDrag.clickTolerance,
            let destination = SettingsSwitchDrag.selection(
              isOn: isOn, translation: value.translation, rightToLeft: rightToLeft)
          else { return }
          if destination != (lastDetent ?? isOn) { feedback(.sliderStep) }
          lastDetent = destination
        }
        .onEnded { value in
          if let selected = SettingsSwitchDrag.selection(
            isOn: isOn, translation: value.translation, rightToLeft: rightToLeft)
          {
            let horizontal = abs(value.translation.width)
            change(
              to: selected,
              response: horizontal >= SettingsSwitchDrag.clickTolerance ? .snap : .control)
          }
          lastDetent = nil
        }
    )
    .onChange(of: pressing) { if !pressing { lastDetent = nil } }
    .onKeyPress(.return) {
      change(to: !isOn)
      return .handled
    }
    .onKeyPress(.leftArrow) {
      change(to: rightToLeft)
      return .handled
    }
    .onKeyPress(.rightArrow) {
      change(to: !rightToLeft)
      return .handled
    }
  }

  private var track: some View {
    let shape = Capsule()
    let night = scheme == .dark
    return
      shape
      .fill(Color(white: night ? (contrast == .increased ? 0.35 : 0.24) : 0.73))
      .overlay {
        shape.fill(
          LinearGradient(
            colors: [tone.opacity(0.86), tone], startPoint: .topLeading, endPoint: .bottomTrailing
          )
        )
        .opacity(engagement)
      }
      .overlay {
        if differentiate {
          ZStack {
            Capsule().fill(.white).frame(width: 1.5, height: 7).offset(x: -10)
              .opacity(engagement)
            Circle().strokeBorder(Ink.text, lineWidth: 1).frame(width: 6, height: 6).offset(x: 10)
              .opacity(1 - engagement)
          }
          .scaleEffect(x: rightToLeft ? -1 : 1, y: 1)
        }
      }
      .frame(width: 46, height: 22)
      .animation(travelSpring, value: engagement)
  }

  private var thumb: some View {
    let shape = Capsule()
    let lifted = pressing && moves
    return
      shape
      .fill(
        LinearGradient(
          colors: [.white, Color(white: 0.94)], startPoint: .top, endPoint: .bottom)
      )
      .opacity(lifted && !reduceTransparency ? 0.88 : 1)
      .background {
        if lifted && !reduceTransparency {
          Color.clear.liquidFinish(in: shape, clear: true)
        }
      }
      .frame(width: lifted ? 27 : 23, height: lifted ? 20 : 17)
      .shadow(color: .black.opacity(lifted ? 0.24 : 0.18), radius: lifted ? 3 : 1.8, y: 1)
      .animation(pressSpring, value: lifted)
      .allowsHitTesting(false)
  }

  private func change(to value: Bool, response: NotchFeedback = .control) {
    guard enabled, value != isOn else { return }
    isOn = value
    feedback(response)
  }
}
