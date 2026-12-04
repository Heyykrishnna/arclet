import AppKit
import SwiftUI

struct DotClock: View {
  let time: String
  var color: Color = Ink.text

  private static let digits: [[String]] = [
    ["01110", "11011", "10001", "10001", "10001", "11011", "01110"],
    ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    ["11111", "10000", "10000", "11110", "00001", "10001", "01110"],
    ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
    ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
  ]

  var body: some View {
    Canvas { context, size in
      let units = time.reduce(0) { $0 + ($1 == ":" ? 3 : 6) }
      let pitch = min(size.width / CGFloat(max(1, units - 1)), size.height / 7)
      let radius = pitch * 0.32
      var column = 0
      let origin = CGPoint(
        x: (size.width - CGFloat(max(1, units - 1)) * pitch) / 2,
        y: (size.height - pitch * 7) / 2
      )

      func dot(_ x: Int, _ y: Int) {
        let bounds = CGRect(
          x: origin.x + (CGFloat(x) + 0.5) * pitch - radius,
          y: origin.y + (CGFloat(y) + 0.5) * pitch - radius,
          width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: bounds), with: .color(color))
      }

      for character in time {
        if let digit = character.wholeNumberValue, Self.digits.indices.contains(digit) {
          for (row, pattern) in Self.digits[digit].enumerated() {
            for (offset, pixel) in pattern.enumerated() where pixel == "1" {
              dot(column + offset, row)
            }
          }
          column += 6
        } else {
          dot(column, 2)
          dot(column, 4)
          column += 3
        }
      }
    }
    .accessibilityHidden(true)
  }
}

enum TimerAdjustment {
  static let step = 15
  static let pointsPerStep: CGFloat = 8

  static func seconds(from start: Int, by points: CGFloat) -> Int {
    guard points.isFinite else { return start }
    let limit = CGFloat(TimerState.adjustmentRange.upperBound / step)
    let steps = min(limit, max(-limit, points / pointsPerStep))
    return seconds(from: start, adding: Int(steps.rounded()) * step)
  }

  static func seconds(from start: Int, adding offset: Int) -> Int {
    guard offset != 0, start != 0 || offset > 0 else { return start }
    let range = TimerState.adjustmentRange
    return min(range.upperBound, max(range.lowerBound, start + offset))
  }

  static func releaseTranslation(_ translation: CGFloat, predicted: CGFloat) -> CGFloat {
    guard translation.isFinite, predicted.isFinite else { return translation }
    let maximumGlide = pointsPerStep * 6
    let lead = (predicted - translation) * 0.32
    return translation + min(maximumGlide, max(-maximumGlide, lead))
  }
}

struct TimerScrub {
  let initialSeconds: Int
  private(set) var seconds: Int
  private(set) var rulerSeconds: Double

  init(seconds: Int) {
    initialSeconds = seconds
    self.seconds = seconds
    rulerSeconds = Double(seconds)
  }

  mutating func update(translation: CGFloat) -> Bool {
    guard translation.isFinite else { return false }
    let rawSeconds =
      Double(initialSeconds)
      + Double(translation / TimerAdjustment.pointsPerStep) * Double(TimerAdjustment.step)
    rulerSeconds = min(Double(TimerState.adjustmentRange.upperBound), max(0, rawSeconds))
    let next = TimerAdjustment.seconds(from: initialSeconds, by: translation)
    guard next != seconds else { return false }
    seconds = next
    return true
  }
}

struct TimerRuler: View, Animatable {
  var seconds: Double
  let color: Color
  let engaged: Bool
  @ViewState private var hovered = false
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  nonisolated var animatableData: Double {
    get { seconds }
    set { seconds = newValue }
  }

  var body: some View {
    let emphasized = engaged || hovered
    Canvas { context, size in
      let spacing = TimerAdjustment.pointsPerStep
      let phase = seconds / Double(TimerAdjustment.step)
      let center = Int(phase.rounded(.down))
      let visible = Int((size.width / (2 * spacing)).rounded(.up)) + 1
      let first = max(0, center - visible)
      let last = min(TimerState.adjustmentRange.upperBound / TimerAdjustment.step, center + visible)
      guard first <= last else { return }
      for index in first...last {
        let x = size.width / 2 + (CGFloat(index) - phase) * spacing
        let major = index.isMultiple(of: 4)
        let length: CGFloat = major ? 13 : index.isMultiple(of: 2) ? 8 : 5
        let bounds = CGRect(x: x - 0.5, y: 19 - length, width: 1, height: length)
        context.fill(
          Path(roundedRect: bounds, cornerRadius: 0.5),
          with: .color(color.opacity(major ? 0.70 : 0.42)))
        if major {
          let label = Text("\(index / 4)m")
            .font(.system(size: 8, weight: .medium, design: .monospaced))
            .foregroundStyle(color.opacity(0.79))
          context.draw(label, at: CGPoint(x: x, y: 28))
        }
      }
    }
    .mask {
      LinearGradient(
        stops: [
          .init(color: .clear, location: 0), .init(color: .black, location: 0.15),
          .init(color: .black, location: 0.85), .init(color: .clear, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }
    .overlay(alignment: .top) {
      Capsule().fill(color)
        .frame(width: emphasized ? 3 : 2, height: 20)
        .shadow(color: color.opacity(emphasized ? 0.33 : 0.16), radius: 3)
        .padding(.top, 2)
    }
    .frame(height: 35)
    .background {
      RoundedRectangle(cornerRadius: 9)
        .fill(color.opacity(emphasized ? 0.085 : 0.05))
    }
    .overlay {
      RoundedRectangle(cornerRadius: 9)
        .strokeBorder(color.opacity(engaged ? 0.25 : 0.10))
        .allowsHitTesting(false)
    }
    .contentShape(Rectangle())
    .onHover { hovered = $0 }
    .animation(
      reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control), value: hovered)
  }
}

struct TimerScrollSession {
  private(set) var translation: CGFloat = 0

  mutating func reset() {
    translation = 0
  }

  mutating func advance(deltaX: CGFloat, deltaY: CGFloat, precise: Bool) -> CGFloat {
    guard deltaX.isFinite, deltaY.isFinite else { return translation }
    let primary = abs(deltaX) >= abs(deltaY) * 0.6 ? -deltaX : deltaY
    let scale: CGFloat = precise ? 1.15 : 8.0
    translation += primary * scale
    return translation
  }
}

enum ScrollGestureEvent {
  case began(deltaX: CGFloat, deltaY: CGFloat, precise: Bool)
  case changed(deltaX: CGFloat, deltaY: CGFloat, precise: Bool)
  case ended
  case discrete(deltaX: CGFloat, deltaY: CGFloat, precise: Bool)
}

@MainActor
final class ScrollWheelHostView: NSView {
  var onEvent: ((ScrollGestureEvent) -> Void)?
  private nonisolated(unsafe) var monitor: Any?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
      self?.handle(event)
      return event
    }
  }

  required init?(coder: NSCoder) { nil }

  deinit {
    if let monitor {
      NSEvent.removeMonitor(monitor)
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  private func handle(_ event: NSEvent) {
    guard let window, event.window === window else { return }
    let location = convert(event.locationInWindow, from: nil)
    guard bounds.contains(location) else { return }
    let precise = event.hasPreciseScrollingDeltas
    if event.phase == .began || event.phase == .mayBegin {
      onEvent?(
        .began(deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY, precise: precise))
    } else if event.phase == .changed {
      onEvent?(
        .changed(deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY, precise: precise))
    } else if event.phase == .ended || event.phase == .cancelled {
      onEvent?(.ended)
    } else if event.phase.isEmpty && event.momentumPhase.isEmpty {
      onEvent?(
        .discrete(deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY, precise: precise))
    }
  }
}

struct ScrollWheelSurface: NSViewRepresentable {
  let onEvent: @MainActor (ScrollGestureEvent) -> Void

  func makeNSView(context: Context) -> ScrollWheelHostView {
    let view = ScrollWheelHostView()
    view.onEvent = onEvent
    return view
  }

  func updateNSView(_ nsView: ScrollWheelHostView, context: Context) {
    nsView.onEvent = onEvent
  }
}

struct TimerGlass: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.notchWindowGlassEnabled) private var effectsEnabled
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
    let light = scheme == .light
    ZStack {
      if effectsEnabled && !reduceTransparency {
        shape.fill(.ultraThinMaterial)
      }
      shape.fill(
        LinearGradient(
          colors: light
            ? [
              Color(red: 1, green: 0.90, blue: 0.72).opacity(0.76),
              Color(red: 0.99, green: 0.78, blue: 0.56).opacity(0.58),
              Color(red: 0.99, green: 0.91, blue: 0.80).opacity(0.72),
            ]
            : [
              Color(red: 0.34, green: 0.20, blue: 0.11).opacity(0.74),
              Color(red: 0.14, green: 0.09, blue: 0.06).opacity(0.66),
            ],
          startPoint: .topLeading, endPoint: .bottomTrailing
        )
      )
      shape.fill(
        RadialGradient(
          colors: [Color.white.opacity(light ? 0.42 : 0.14), .clear],
          center: .topLeading, startRadius: 0, endRadius: 230)
      )
      shape.strokeBorder(
        LinearGradient(
          colors: [.white.opacity(light ? 0.78 : 0.26), .white.opacity(light ? 0.24 : 0.09)],
          startPoint: .topLeading, endPoint: .bottomTrailing))
    }
    .shadow(
      color: light
        ? Color(red: 0.24, green: 0.15, blue: 0.06).opacity(0.10)
        : Color.black.opacity(0.28),
      radius: 10, x: 0, y: 5
    )
    .accessibilityHidden(true)
  }
}
