import SwiftUI

enum SlideConfirmation {
  static let threshold = 0.9

  static func progress(_ translation: CGFloat, travel: CGFloat) -> CGFloat {
    guard translation.isFinite, travel.isFinite, travel > 0 else { return 0 }
    return min(1, max(0, translation / travel))
  }

  static func shouldConfirm(
    start: CGFloat, thumbWidth: CGFloat, translation: CGFloat, travel: CGFloat
  )
    -> Bool
  {
    start >= 0 && start <= thumbWidth && progress(translation, travel: travel) >= threshold
  }
}

struct SlideToConfirm: View {
  let tint: Color
  let confirmed: Bool
  let confirm: () -> Void
  @ViewState private var progress: CGFloat = 0
  @GestureState private var dragging = false
  @FocusState private var focused: Bool
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchRequestKeyboard) private var requestKeyboard
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private let diameter: CGFloat = 23
  private let inset: CGFloat = 3
  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control)
  }

  var body: some View {
    GeometryReader { proxy in
      let travel = max(0, proxy.size.width - diameter - 2 * inset)
      let position: CGFloat = confirmed ? 1 : progress
      ZStack(alignment: .leading) {
        GlassControlChrome(
          shape: Capsule(), tint: tint, strength: focused || confirmed ? 0.16 : 0.07
        )
        GlassControlChrome(shape: Capsule(), tint: tint, strength: 0.23)
          .frame(width: min(proxy.size.width, diameter + 2 * inset + position * travel))
          .opacity(Double(position) * 0.9)
        Text(confirmed ? "Stopped" : "Slide to stop")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(Ink.text)
          .frame(maxWidth: .infinity, alignment: confirmed ? .leading : .trailing)
          .padding(.horizontal, 13)
          .opacity(confirmed ? 1 : 1 - Double(progress) * 0.8)
        thumb
          .offset(x: inset + position * travel)
      }
      .contentShape(Capsule())
      .gesture(
        DragGesture(minimumDistance: 3)
          .updating($dragging) { _, active, _ in active = true }
          .onChanged { value in
            guard !confirmed, value.startLocation.x >= 0, value.startLocation.x <= diameter + inset
            else {
