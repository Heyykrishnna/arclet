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

  static func rubberBandFraction(_ raw: Double) -> Double {
    guard raw.isFinite else { return 0 }
    if raw < 0 {
      return -0.028 * (1 - exp(raw * 10))
    }
    if raw > 1 {
      return 1 + 0.028 * (1 - exp(-(raw - 1) * 10))
    }
    return raw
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
  @ViewState private var dragFraction: Double?
  @ViewState private var lastDetent: Int?
  @ViewState private var atEdge = false
  @ViewState private var settled: (value: Double, until: Date)?
  @ViewState private var glideDrag = false
  @GestureState private var isDragging = false
  @ViewState private var hovering = false
  @FocusState private var focused: Bool
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var scale: SliderScale { SliderScale(range: range, step: step) }
  private var motionEnabled: Bool { !reducedMotion && !systemReducedMotion }

  private var activeSettledValue: Double? {
    guard let settled, Date() < settled.until else { return nil }
    return settled.value
  }

  private var displayedValue: Double { drag?.value ?? activeSettledValue ?? value }

  private var visualFraction: Double {
    if let dragFraction {
      return dragFraction
    }
    return scale.normalized(activeSettledValue ?? value)
  }

  private var hoverMotion: Animation? {
    motionEnabled ? .spring(duration: 0.20, bounce: 0.14) : nil
  }

  private var settleMotion: Animation? {
    motionEnabled ? .spring(duration: 0.24, bounce: 0.12) : nil
  }

  var body: some View {
    HStack(spacing: 5) {
      if readout == .time {
        Text(SliderReadout.time.text(for: displayedValue))
          .frame(width: 40, alignment: .leading)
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
    .onChange(of: value) { _, newValue in
      guard drag == nil, let settled else { return }
      let tolerance = max(step ?? 0.5, (range.upperBound - range.lowerBound) * 0.008)
      if abs(newValue - settled.value) <= tolerance || Date() >= settled.until {
        self.settled = nil
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(
      readout?.text(for: displayedValue)
        ?? displayedValue.formatted(.number.precision(.fractionLength(0...1)))
    )
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: adjust(1)
      case .decrement: adjust(-1)
      @unknown default: break
      }
    }
  }

  private var sliderTrack: some View {
    GeometryReader { proxy in
      let inset = min(11.0, proxy.size.width / 2)
      let span = max(1, proxy.size.width - inset * 2)
      let rawFraction = visualFraction
      let fillFraction = min(1.032, max(0, rawFraction))
      let thumbEngaged = drag != nil || hovering
      let centerY = proxy.size.height / 2

      ZStack(alignment: .leading) {
        Capsule()
          .fill(Ink.text.opacity(hovering || drag != nil ? 0.22 : 0.16))
          .frame(width: span, height: drag != nil ? 5.5 : 4.5)
          .position(x: inset + span / 2, y: centerY)
        Capsule()
          .fill(accent.opacity(drag != nil ? 0.96 : 0.85))
          .frame(width: max(4, span * fillFraction), height: drag != nil ? 5.5 : 4.5)
          .position(x: inset + max(4, span * fillFraction) / 2, y: centerY)
        Capsule()
          .fill(Ink.popover.opacity(0.92))
          .overlay {
            Capsule()
              .strokeBorder(
                focused
                  ? accent
                  : Color.white.opacity(drag != nil ? 0.82 : hovering ? 0.65 : 0.48),
                lineWidth: focused ? 1.3 : 1)
          }
          .shadow(
            color: Color.black.opacity(drag != nil ? 0.30 : 0.20),
            radius: drag != nil ? 5 : 2.5, x: 0, y: drag != nil ? 2 : 1
          )
          .frame(width: 17, height: 11)
          .scaleEffect(motionEnabled ? (drag != nil ? 1.18 : hovering ? 1.08 : 1) : 1)
          .position(x: inset + span * rawFraction, y: centerY)
          .animation(hoverMotion, value: thumbEngaged)
          .animation(glideDrag ? settleMotion : nil, value: rawFraction)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .onHover { hovering = $0 }
      .gesture(
        DragGesture(minimumDistance: 0)
          .updating($isDragging) { _, active, _ in active = true }
          .onChanged { event in
            let raw = (event.location.x - inset) / span
            let banded = SliderDrag.rubberBandFraction(raw)
            let draft = scale.continuousValue(at: raw)
            let isTap = event.translation == .zero
            if isTap, motionEnabled {
              glideDrag = true
              withAnimation(settleMotion) {
                dragFraction = banded
              }
            } else {
              glideDrag = false
              dragFraction = banded
            }
            emitDragHaptics(rawFraction: raw)
            updateDrag(to: draft, at: event.time)
          }
          .onEnded { event in
            glideDrag = true
            let raw = (event.location.x - inset) / span
            let destination = scale.value(at: raw)
            let targetFraction = scale.normalized(destination)
            withAnimation(settleMotion) {
              dragFraction = targetFraction
              settled = (destination, Date().addingTimeInterval(0.45))
            }
            if destination != value { value = destination }
            clearDrag()
            feedback(.snap)
          }
      )
      .onChange(of: isDragging) { _, active in
        if !active { clearDrag() }
      }
    }
    .frame(height: height)
  }

  private func updateDrag(to draft: Double, at date: Date) {
    if drag == nil {
      focused = true
      settled = nil
    }
    var next = drag ?? SliderDrag(value: draft)
    next.value = draft
    let shouldPreview = (onPreview != nil || appliesDuringDrag) && next.takePreview(at: date)
    if next != drag { drag = next }
    guard shouldPreview else { return }
    if appliesDuringDrag {
      let updated = scale.quantized(draft)
      if updated != value { value = updated }
    }
    onPreview?(draft)
  }

  private func emitDragHaptics(rawFraction: Double) {
    let clamped = min(1, max(0, rawFraction))
    let detent = Int((clamped * 20).rounded())
    let hitEdge = rawFraction <= 0 || rawFraction >= 1
    if hitEdge && !atEdge {
      feedback(.boundary)
      atEdge = true
      lastDetent = detent
      return
    }
    if !hitEdge {
      atEdge = false
    }
    if let previous = lastDetent {
      if previous != detent {
        feedback(.sliderStep)
      }
    }
    lastDetent = detent
  }

  private func clearDrag() {
    guard drag != nil || dragFraction != nil else { return }
    drag = nil
    dragFraction = nil
    lastDetent = nil
    atEdge = false
    onPreview?(nil)
  }

  private func adjust(_ direction: Double) {
    let amount = increment ?? step ?? (range.upperBound - range.lowerBound) / 20
    let updated = scale.quantized(value + direction * amount)
    guard updated != value else { return }
    settled = (updated, Date().addingTimeInterval(0.25))
    value = updated
    feedback(.selection)
  }
}
