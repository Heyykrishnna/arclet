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

extension BackdropRGB {
  fileprivate var colorStrength: Double { max(red, green, blue) - min(red, green, blue) }

  fileprivate static func average(_ colors: ArraySlice<BackdropRGB>) -> BackdropRGB {
    let count = Double(colors.count)
    return BackdropRGB(
      red: colors.reduce(0) { $0 + $1.red } / count,
      green: colors.reduce(0) { $0 + $1.green } / count,
      blue: colors.reduce(0) { $0 + $1.blue } / count)
  }

  fileprivate func lifted(by amount: Double) -> BackdropRGB {
    BackdropRGB(
      red: red + (1 - red) * amount, green: green + (1 - green) * amount,
      blue: blue + (1 - blue) * amount)
  }

  fileprivate func distance(to other: BackdropRGB) -> Double {
    abs(red - other.red) + abs(green - other.green) + abs(blue - other.blue)
  }
}

struct AlbumHalo: View {
  let theme: AlbumTheme
  var playing = false
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.notchSnapshot) private var snapshot

  var body: some View {
    let animated = playing && !snapshot && !reducedMotion && !systemReducedMotion
    TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animated)) { context in
      let phase = animated ? context.date.timeIntervalSinceReferenceDate : 0
      let pulse = animated ? (sin(phase * 1.65) + 1) * 0.5 : 0.35
      let drift = animated ? cos(phase * 1.1) : 0
      let primary = theme.primary.color
      let secondary = theme.secondary.color
      RoundedRectangle(cornerRadius: 16)
        .fill(
          RadialGradient(
            colors: [
              primary.opacity((scheme == .light ? 0.36 : 0.28) + pulse * (playing ? 0.14 : 0)),
              .clear,
            ],
            center: UnitPoint(x: 0.18 + drift * 0.03, y: 0.64 - drift * 0.04),
            startRadius: 8,
            endRadius: 184 + pulse * 36
          )
        )
        .overlay {
          RoundedRectangle(cornerRadius: 16).fill(
            LinearGradient(
              colors: [
                .clear,
                secondary.opacity(
                  (scheme == .light ? 0.15 : 0.075) + pulse * (playing ? 0.065 : 0)),
              ],
              startPoint: .leading,
              endPoint: UnitPoint(x: 0.96, y: 0.88 - drift * 0.08)
            )
          )
        }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
