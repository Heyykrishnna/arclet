import AppKit
import ImageIO
import Observation
import SwiftUI
import UniformTypeIdentifiers

enum BackdropStyle: String, CaseIterable, Identifiable {
  case black = "Black"
  case coast = "Coast"
  case color = "Solid color"
  case photo = "Photo"

  var id: Self { self }
}

struct BackdropRGB: Codable, Equatable, Sendable {
  let red: Double
  let green: Double
  let blue: Double

  static let sea = BackdropRGB(red: 0.68, green: 0.85, blue: 0.85)

  init(red: Double, green: Double, blue: Double) {
    func channel(_ value: Double) -> Double { value.isFinite ? min(1, max(0, value)) : 0 }
    self.red = channel(red)
    self.green = channel(green)
    self.blue = channel(blue)
  }

  init?(hex: String) {
    let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    let digits = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
    guard digits.utf8.count == 6,
      digits.utf8.allSatisfy({
        (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
      }), let rgb = UInt32(digits, radix: 16)
    else { return nil }
    self.init(
      red: Double((rgb >> 16) & 0xFF) / 255,
      green: Double((rgb >> 8) & 0xFF) / 255,
      blue: Double(rgb & 0xFF) / 255)
  }

  var hex: String {
    String(
      format: "#%02X%02X%02X", Int((red * 255).rounded()),
      Int((green * 255).rounded()), Int((blue * 255).rounded()))
  }

  var color: Color { Color(red: red, green: green, blue: blue) }
  var brightness: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
}

