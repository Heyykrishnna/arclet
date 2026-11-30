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
    quantized(range.lowerBound + min(1, max(0, fraction)) * (range.upperBound - range.lowerBound))
  }

  func quantized(_ value: Double) -> Double {
    let clamped = min(range.upperBound, max(range.lowerBound, value))
    guard let step, step > 0, clamped != range.upperBound else { return clamped }
    let rounded = ((clamped - range.lowerBound) / step).rounded()
    return min(range.upperBound, range.lowerBound + rounded * step)
  }
}

