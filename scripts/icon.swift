import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else {
  fatalError("Provide the SVG source and the destination path for the app icon")
}

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
guard let artwork = NSImage(contentsOf: source),
  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
else { fatalError("Cannot load Arclet icon artwork") }

let representations = [
  ("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128), ("ic08", 256),
  ("ic09", 512), ("ic10", 1024),
]
var container = Data()

func appendLength(_ length: Int, to data: inout Data) {
  var value = UInt32(length).bigEndian
  withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
}

for (type, pixels) in representations {
  guard
    let canvas = CGContext(
      data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
      space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
  else { fatalError("Cannot create icon canvas") }
  let bounds = CGRect(x: 0, y: 0, width: pixels, height: pixels)
  let padding = (bounds.width * 0.075).rounded()
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
  artwork.draw(in: bounds.insetBy(dx: padding, dy: padding))
  NSGraphicsContext.restoreGraphicsState()

  let png = NSMutableData()
  guard let icon = canvas.makeImage(),
    let target = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
  else { fatalError("Cannot write icon") }
  CGImageDestinationAddImage(target, icon, nil)
  guard CGImageDestinationFinalize(target) else { fatalError("Cannot encode icon") }
  container.append(contentsOf: type.utf8)
  appendLength(png.length + 8, to: &container)
  container.append(png as Data)
}

var icon = Data("icns".utf8)
appendLength(container.count + 8, to: &icon)
icon.append(container)
try icon.write(to: destination, options: .atomic)
