import AppKit
import ImageIO
import Observation
import SwiftUI
import UniformTypeIdentifiers

enum BackdropStyle: String, CaseIterable, Identifiable {
  case liquid = "Liquid Glass"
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

@MainActor
@Observable
final class BackdropPreferences {
  private let defaults: UserDefaults
  private let directory: URL
  private var imageURL: URL { directory.appendingPathComponent("Background.jpg") }

  var style: BackdropStyle = .liquid {
    didSet { defaults.set(style.rawValue, forKey: "backgroundStyle") }
  }
  var color = BackdropRGB.sea {
    didSet { defaults.set(try? JSONEncoder().encode(color), forKey: "backgroundColor") }
  }
  private(set) var photo: NSImage?
  private(set) var photoIsLight = false
  private(set) var importing = false
  private(set) var systemIsDark: Bool
  private var appearanceObserver: SystemThemeObserver?

  init(
    defaults: UserDefaults,
    directory: URL = URL.applicationSupportDirectory.appendingPathComponent(
      "Arclet", isDirectory: true),
    systemIsDark: Bool? = nil
  ) {
    self.defaults = defaults
    self.directory = directory
    self.systemIsDark = systemIsDark ?? SystemTheme.currentIsDark
    style =
      defaults.string(forKey: "backgroundStyle").flatMap(BackdropStyle.init(rawValue:)) ?? .liquid
    if let data = defaults.data(forKey: "backgroundColor"),
      let value = try? JSONDecoder().decode(BackdropRGB.self, from: data)
    {
      color = BackdropRGB(red: value.red, green: value.green, blue: value.blue)
    }
    photo = NSImage(contentsOf: imageURL)
    photoIsLight = defaults.bool(forKey: "backgroundPhotoIsLight")
    if style == .photo, photo == nil { style = .liquid }
    if systemIsDark == nil {
      appearanceObserver = SystemThemeObserver { [weak self] isDark in
        self?.syncSystemAppearance(isDark)
      }
    }
  }

  func syncSystemAppearance(_ isDark: Bool? = nil) {
    let resolved = isDark ?? SystemTheme.currentIsDark
    if systemIsDark != resolved {
      systemIsDark = resolved
    }
  }

  var appearance: ColorScheme {
    switch style {
    case .liquid: systemIsDark ? .dark : .light
    case .black: .dark
    case .coast: .light
    case .color: color.brightness >= 0.52 ? .light : .dark
    case .photo: photoIsLight ? .light : .dark
    }
  }

  func choosePhoto(report: @escaping (String) -> Void) {
    guard !importing else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.title = "Choose a Background Photo"
    FileDialog.show(panel) { response in
      guard response == .OK, let url = panel.url else { return }
      self.importing = true
      Task {
        defer { self.importing = false }
        do {
          try await self.importPhoto(from: url)
        } catch {
          report(
            (error as? BackdropImage.ImportError)?.errorDescription
              ?? "The background photo could not be saved.")
        }
      }
    }
  }

  func importPhoto(from url: URL) async throws {
    let imported = try await Task.detached(priority: .userInitiated) {
      try BackdropImage.load(from: url)
    }.value
    guard let image = NSImage(data: imported.data) else { throw BackdropImage.ImportError.decode }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try imported.data.write(to: imageURL, options: .atomic)
    photo = image
    photoIsLight = imported.light
    defaults.set(imported.light, forKey: "backgroundPhotoIsLight")
    style = .photo
  }
}

struct PanelBackdrop: View {
  let background: BackdropPreferences
  let width: CGFloat
  let height: CGFloat
  let hardware: Bool
  let progress: Double
  @Environment(\.accessibilityReduceTransparency) private var reducedTransparency

  var body: some View {
    ZStack {
      Color.black.opacity(background.style == .liquid ? max(0, 1 - progress * 1.15) : 1)
      switch background.style {
      case .liquid:
        LiquidGlassBackdrop(
          width: width,
          height: height,
          hardware: hardware,
          progress: progress,
          isDark: background.systemIsDark,
          reducedTransparency: reducedTransparency
        )
      case .black:
        EmptyView()
      case .coast:
        CoastalLighting(width: width, height: height, reducedTransparency: reducedTransparency)
          .opacity(progress)
      case .color:
        background.color.color.opacity(progress)
      case .photo:
        if let image = background.photo {
          Image(nsImage: image).resizable().scaledToFill()
            .frame(width: width, height: height)
            .clipped()
            .overlay {
              background.photoIsLight ? Color.white.opacity(0.38) : Color.black.opacity(0.34)
            }
            .opacity(progress)
        }
      }
    }
    .frame(width: width, height: height)
    .accessibilityHidden(true)
  }
}
