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

  var body: some View {
    let emphasized = engaged || hovered
    Canvas { context, size in
      let spacing = size.width / 30
      let phase = (Double(seconds) / Double(TimerAdjustment.step)).truncatingRemainder(
        dividingBy: 4)
      for index in -20...20 {
        let x = size.width / 2 + (CGFloat(index) + phase) * spacing
        let major = index.isMultiple(of: 4)
        let length: CGFloat = major ? 12 : 6
        let bounds = CGRect(x: x - 0.5, y: (size.height - length) / 2, width: 1, height: length)
        let opacity = major ? 0.44 : 0.22
        context.fill(
          Path(roundedRect: bounds, cornerRadius: 0.5),
          with: .color(color.opacity(emphasized ? opacity + 0.10 : opacity)))
      }
    }
    .mask {
      LinearGradient(
        stops: [
          .init(color: .clear, location: 0), .init(color: .black, location: 0.15),
          .init(color: .black, location: 0.85), .init(color: .clear, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }
    .overlay {
      Capsule().fill(color)
        .frame(width: emphasized ? 3 : 2, height: emphasized ? 22 : 18)
        .shadow(color: color.opacity(emphasized ? 0.33 : 0.16), radius: 3)
    }
    .frame(height: 30)
    .contentShape(Rectangle())
    .onHover { hovered = $0 }
    .animation(
      reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control), value: hovered)
  }
}

struct TimerGlass: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
    let light = scheme == .light
    shape.fill(
      LinearGradient(
        colors: light
          ? [
            Color(red: 1, green: 0.88, blue: 0.64),
            Color(red: 0.99, green: 0.74, blue: 0.53).opacity(0.73),
            Color(red: 0.99, green: 0.89, blue: 0.78).opacity(0.90),
          ]
          : [Color(red: 0.32, green: 0.18, blue: 0.10), Color(red: 0.14, green: 0.09, blue: 0.06)],
        startPoint: .topLeading, endPoint: .bottomTrailing
      )
    )
    .overlay {
      shape.fill(
        RadialGradient(
          colors: [Color.white.opacity(light ? 0.46 : 0.16), .clear],
          center: .topLeading, startRadius: 0, endRadius: 230)
      )
    }
    .overlay {
      shape.strokeBorder(
        LinearGradient(
          colors: [.white.opacity(light ? 0.75 : 0.24), .white.opacity(0.18)],
          startPoint: .topLeading, endPoint: .bottomTrailing))
    }
    .accessibilityHidden(true)
  }
}
