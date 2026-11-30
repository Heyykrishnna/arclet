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

