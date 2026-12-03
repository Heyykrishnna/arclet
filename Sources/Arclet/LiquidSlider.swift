import SwiftUI

struct SliderScale {
  let range: ClosedRange<Double>
  var step: Double?

  func normalized(_ value: Double) -> Double {
    let distance = range.upperBound - range.lowerBound
    guard distance > 0 else { return 0 }
    return min(1, max(0, (value - range.lowerBound) / distance))
  }

  func value(at fraction: Double) -> Double {
    quantized(continuousValue(at: fraction))
  }

  func continuousValue(at fraction: Double) -> Double {
    range.lowerBound + min(1, max(0, fraction)) * (range.upperBound - range.lowerBound)
  }

  func quantized(_ value: Double) -> Double {
    let clamped = min(range.upperBound, max(range.lowerBound, value))
    guard let step, step > 0, clamped != range.upperBound else { return clamped }
    let rounded = ((clamped - range.lowerBound) / step).rounded()
    return min(range.upperBound, range.lowerBound + rounded * step)
  }
}

struct SliderDrag: Equatable {
  var value: Double
  private var previewDate: Date?

  init(value: Double) { self.value = value }

  mutating func takePreview(at date: Date) -> Bool {
    guard previewDate.map({ date.timeIntervalSince($0) >= 1.0 / 15 }) ?? true else { return false }
    previewDate = date
    return true
  }
}

enum SliderReadout: Equatable {
  case time, percentage

  @MainActor func text(for value: Double) -> String {
    switch self {
    case .time: Workspace.clockText(Int(value))
    case .percentage: "\(Int((value * 100).rounded()))%"
    }
  }
}

struct LiquidSlider: View {
  let title: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  var step: Double?
  var increment: Double?
  var readout: SliderReadout?
  var accent = Ink.text
  var height: CGFloat = 28
  var onEditingChanged: (Bool) -> Void = { _ in }
  @ViewState private var dragging = false
  @ViewState private var hovering = false
  @FocusState private var focused: Bool
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var scale: SliderScale { SliderScale(range: range, step: step) }
  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control)
  }

  var body: some View {
    GeometryReader { proxy in
      let inset = min(14, proxy.size.width / 2)
      let span = max(1, proxy.size.width - inset * 2)
      let fraction = scale.normalized(value)
      ZStack(alignment: .leading) {
        Capsule().fill(Ink.text.opacity(0.18)).frame(width: span, height: 5)
          .offset(x: inset)
        Capsule()
          .fill(
            LinearGradient(
              colors: [accent.opacity(0.60), accent], startPoint: .leading, endPoint: .trailing)
          )
          .frame(width: span * fraction, height: 5)
          .offset(x: inset)
        Capsule()
          .fill(Color.white.opacity(dragging ? 0.38 : 0.60))
          .overlay {
            Capsule().strokeBorder(
              focused ? accent : .white.opacity(0.66), lineWidth: focused ? 2 : 1)
          }
          .frame(width: 20, height: 14)
          .liquidFinish(in: Capsule(), clear: true)
          .shadow(color: accent.opacity(0.22), radius: 3, x: 0, y: 1)
          .scaleEffect(dragging ? 1.22 : hovering ? 1.07 : 1)
          .animation(motion, value: dragging)
          .animation(motion, value: hovering)
          .position(x: inset + span * fraction, y: proxy.size.height / 2)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { gesture in
            if !dragging {
              dragging = true
              focused = true
              onEditingChanged(true)
            }
            value = scale.value(at: Double((gesture.location.x - inset) / span))
          }
          .onEnded { gesture in
            value = scale.value(at: Double((gesture.location.x - inset) / span))
            dragging = false
            onEditingChanged(false)
            feedback(.selection)
          }
      )
    }
    .frame(height: height)

    .onHover { hovering = $0 }
    .focusable()
    .focusEffectDisabled()
    .focused($focused)
    .onKeyPress(.leftArrow) {
      adjust(-1)
      return .handled
    }
    .onKeyPress(.rightArrow) {
      adjust(1)
      return .handled
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(valueLabel ?? value.formatted(.number.precision(.fractionLength(0...1))))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: adjust(1)
      case .decrement: adjust(-1)
      @unknown default: break
      }
    }
  }

  private func adjust(_ direction: Double) {
    let amount = increment ?? step ?? (range.upperBound - range.lowerBound) / 20
    let updated = scale.quantized(value + direction * amount)
    guard updated != value else { return }
    value = updated
    feedback(.selection)
  }
}
