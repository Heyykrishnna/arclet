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
