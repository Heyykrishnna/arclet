import AppKit
import ImageIO
import SwiftUI

struct AlbumTheme: Equatable, Sendable {
  let primary: BackdropRGB
  let secondary: BackdropRGB

  static func sample(_ data: Data) -> AlbumTheme? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceThumbnailMaxPixelSize: 24,
        ] as CFDictionary),
      let context = CGContext(
        data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      )
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 16))
    guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
    let colors = (0..<256).map { index in
      BackdropRGB(
        red: Double(bytes[index * 4]) / 255, green: Double(bytes[index * 4 + 1]) / 255,
        blue: Double(bytes[index * 4 + 2]) / 255)
    }.filter { $0.brightness > 0.10 && $0.brightness < 0.93 }
    guard !colors.isEmpty else { return nil }
    let ranked = colors.sorted { $0.colorStrength < $1.colorStrength }
    let prominent = ranked.suffix(max(1, ranked.count / 4))
    let primary = BackdropRGB.average(prominent).lifted(by: 0.23)
    let contrast = prominent.max { primary.distance(to: $0) < primary.distance(to: $1) }
    return AlbumTheme(primary: primary, secondary: (contrast ?? primary).lifted(by: 0.34))
  }
}

