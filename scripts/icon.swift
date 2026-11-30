import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
guard CommandLine.arguments.count == 2,
  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
else { fatalError("Provide the destination path for the app icon") }
let destination = URL(fileURLWithPath: CommandLine.arguments[1])

func ink(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
  CGColor(red: r, green: g, blue: b, alpha: a)
}

guard
  let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
  )
else { fatalError("Cannot draw icon") }

let box = CGRect(x: 101, y: 101, width: 822, height: 822)
let shell = CGPath(roundedRect: box, cornerWidth: 181, cornerHeight: 181, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 55, color: ink(0, 0, 0, 0.37))
ctx.setFillColor(ink(0.034, 0.034, 0.041))
ctx.addPath(shell)
ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(shell)
ctx.clip()
let gradient = CGGradient(
  colorsSpace: colorSpace,
  colors: [
    ink(0.19, 0.20, 0.24), ink(0.044, 0.046, 0.053), ink(0.028, 0.028, 0.034),
  ] as CFArray, locations: [0, 0.70, 1])!
ctx.drawLinearGradient(
  gradient, start: CGPoint(x: 201, y: 915), end: CGPoint(x: 780, y: 95), options: [])
ctx.restoreGState()
ctx.setStrokeColor(ink(0.57, 0.60, 0.66, 0.37))
ctx.setLineWidth(3)
ctx.addPath(shell)
ctx.strokePath()

let path = CGMutablePath()
path.move(to: CGPoint(x: 260, y: 383))
path.addQuadCurve(to: CGPoint(x: 407, y: 607), control: CGPoint(x: 339, y: 607))
path.addQuadCurve(to: CGPoint(x: 585, y: 483), control: CGPoint(x: 480, y: 607))
path.addQuadCurve(to: CGPoint(x: 758, y: 631), control: CGPoint(x: 654, y: 483))
ctx.setLineWidth(47)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.setShadow(offset: .zero, blur: 38, color: ink(0.73, 0.80, 0.91, 0.38))
ctx.setStrokeColor(ink(0.89, 0.92, 0.97))
ctx.addPath(path)
ctx.strokePath()

guard let image = ctx.makeImage() else { fatalError("Cannot make icon image") }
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
  else { fatalError("Cannot resize icon") }
  canvas.interpolationQuality = .high
  canvas.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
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
