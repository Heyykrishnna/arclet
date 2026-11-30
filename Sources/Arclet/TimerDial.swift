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
  private static let pointsPerStep: CGFloat = 4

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
}

struct TimerScrub {
  let initialSeconds: Int
  private(set) var seconds: Int

  init(seconds: Int) {
    initialSeconds = seconds
    self.seconds = seconds
  }

  mutating func update(translation: CGFloat) -> Bool {
    let next = TimerAdjustment.seconds(from: initialSeconds, by: translation)
    guard next != seconds else { return false }
    seconds = next
    return true
  }
}

