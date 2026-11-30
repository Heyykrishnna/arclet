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

enum BackdropImage {
  enum ImportError: LocalizedError {
    case size
    case decode

    var errorDescription: String? {
      switch self {
      case .size: "Choose an image smaller than 40 MB."
      case .decode: "Arclet could not open that image."
      }
    }
  }

  static func load(from url: URL) throws -> (data: Data, light: Bool) {
    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard (1...40_000_000).contains(size) else { throw ImportError.size }
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 1800,
          kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    else { throw ImportError.decode }

    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        data, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw ImportError.decode }
    CGImageDestinationAddImage(
      destination, image,
      [
        kCGImageDestinationLossyCompressionQuality: 0.86,
        kCGImageDestinationBackgroundColor: CGColor(gray: 1, alpha: 1),
      ] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw ImportError.decode }
    return (data as Data, light(image))
  }

  private static func light(_ image: CGImage) -> Bool {
    let size = 8
    guard
      let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      )
    else { return false }
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: size, height: size))
    context.interpolationQuality = .medium
    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
    let total = (0..<(size * size)).reduce(0.0) { result, index in
      let first = index * 4
      return result
        + (0.2126 * Double(pixels[first]) + 0.7152 * Double(pixels[first + 1])
          + 0.0722 * Double(pixels[first + 2])) / 255
    }
    return total / Double(size * size) >= 0.55
  }
}

