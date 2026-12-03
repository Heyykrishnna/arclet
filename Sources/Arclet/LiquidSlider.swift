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
  var appliesDuringDrag = false
  var onPreview: ((Double?) -> Void)?
  @ViewState private var drag: SliderDrag?
  @GestureState private var isDragging = false
  @ViewState private var hovering = false
  @FocusState private var focused: Bool
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var scale: SliderScale { SliderScale(range: range, step: step) }
  private var displayedValue: Double { drag?.value ?? value }
  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control)
  }

  var body: some View {
    HStack(spacing: 4) {
      if readout == .time {
        Text(SliderReadout.time.text(for: displayedValue))
          .frame(width: 44, alignment: .leading)
      }
      sliderTrack
      if readout == .percentage {
        Text(SliderReadout.percentage.text(for: displayedValue))
          .frame(minWidth: 28, alignment: .trailing)
      }
    }
    .font(.system(size: 10, design: .monospaced))
    .foregroundStyle(Ink.secondary)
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
