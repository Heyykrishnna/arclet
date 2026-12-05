import AppKit
import CoreImage
import SwiftUI
import Testing

@testable import Arclet

@Test
func mirrorSquareCropCentersAndFlipsHorizontally() throws {
  let width = 160
  let height = 100
  guard
    let ctx = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else {
    Issue.record("Failed to allocate source bitmap")
    return
  }
  ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
  ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
  ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
  ctx.fill(CGRect(x: 35, y: 25, width: 20, height: 50))
  let source = try #require(ctx.makeImage())
  let raw = CIImage(cgImage: source)
  let ciContext = CIContext()

  let mirrored = MirrorFrameProcessor.squareMirrorImage(from: raw, mirrorHorizontally: true)
  #expect(mirrored.extent == CGRect(x: 0, y: 0, width: 100, height: 100))
  let mirroredCG = try #require(ciContext.createCGImage(mirrored, from: mirrored.extent))
  let mirroredRep = NSBitmapImageRep(cgImage: mirroredCG)
  let leftPixel = try #require(mirroredRep.colorAt(x: 15, y: 50)?.usingColorSpace(.sRGB))
  let rightPixel = try #require(mirroredRep.colorAt(x: 85, y: 50)?.usingColorSpace(.sRGB))
  #expect(leftPixel.redComponent < 0.05)
  #expect(rightPixel.redComponent > 0.9)

  let unmirrored = MirrorFrameProcessor.squareMirrorImage(from: raw, mirrorHorizontally: false)
  let unmirroredCG = try #require(ciContext.createCGImage(unmirrored, from: unmirrored.extent))
  let unmirroredRep = NSBitmapImageRep(cgImage: unmirroredCG)
  let originalLeft = try #require(unmirroredRep.colorAt(x: 15, y: 50)?.usingColorSpace(.sRGB))
  #expect(originalLeft.redComponent > 0.9)
}

@Test
func facePoseSmootherSmoothsJitterAndHoldsAcrossBriefMisses() throws {
  var smoother = FacePoseSmoother()
  let first = TrackedFacePose(
    boundingBox: CGRect(x: 0.30, y: 0.30, width: 0.40, height: 0.40),
    leftEyeCenter: CGPoint(x: 0.42, y: 0.56),
    rightEyeCenter: CGPoint(x: 0.58, y: 0.56),
    noseBridge: CGPoint(x: 0.50, y: 0.52),
    mouthCenter: CGPoint(x: 0.50, y: 0.40),
    roll: 0,
    yaw: 0)
  let firstResult = smoother.update(with: first, at: 10.0)
  let seeded = try #require(firstResult)
  #expect(seeded == first)

  let jitter = TrackedFacePose(
    boundingBox: CGRect(x: 0.32, y: 0.32, width: 0.40, height: 0.40),
    leftEyeCenter: CGPoint(x: 0.44, y: 0.58),
    rightEyeCenter: CGPoint(x: 0.60, y: 0.58),
    noseBridge: CGPoint(x: 0.52, y: 0.54),
    mouthCenter: CGPoint(x: 0.52, y: 0.42),
    roll: 0.2,
    yaw: 0.2)
  let secondResult = smoother.update(with: jitter, at: 10.03)
  let smoothed = try #require(secondResult)
  #expect(smoothed.leftEyeCenter.x > first.leftEyeCenter.x)
  #expect(smoothed.leftEyeCenter.x < jitter.leftEyeCenter.x)
  #expect(smoothed.roll > 0 && smoothed.roll < 0.2)

  let held = smoother.update(with: nil, at: 10.18)
  #expect(held == smoothed)
  let expired = smoother.update(with: nil, at: 10.35)
  #expect(expired == nil)
}

@Test @MainActor
func mirrorAestheticStylesAdjustColorToneAndPersistInWorkspace() throws {
  let suite = "app.arclet.mirror-filter.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }

  let workspace = Workspace(defaults: defaults)
  workspace.mirrorCustomization.faceFilter = .wayfarer
  workspace.mirrorCustomization.aestheticStyle = .filmNoir
  workspace.mirrorCustomization.intensity = 1.0
  workspace.mirrorCustomization.warmth = 0.0
  workspace.mirrorCustomization.glow = 0.0
  workspace.mirrorCustomization.mirrorHorizontally = false

  let restored = Workspace(defaults: defaults)
  #expect(restored.mirrorCustomization.faceFilter == .wayfarer)
  #expect(restored.mirrorCustomization.aestheticStyle == .filmNoir)
  #expect(!restored.mirrorCustomization.mirrorHorizontally)

  restored.mirrorCustomization.reset()
  #expect(restored.mirrorCustomization.faceFilter == .none)
  #expect(restored.mirrorCustomization.aestheticStyle == .natural)
  #expect(!restored.mirrorCustomization.mirrorHorizontally)

  let neutralColor = CIColor(red: 0.72, green: 0.52, blue: 0.44, alpha: 1)
  let square = CIImage(color: neutralColor).cropped(to: CGRect(x: 0, y: 0, width: 96, height: 96))
  let processor = MirrorFrameProcessor()

  var noirConfig = MirrorCustomization()
  noirConfig.aestheticStyle = .filmNoir
  noirConfig.intensity = 1.0
  noirConfig.glow = 0.0
  let noir = try #require(processor.render(square: square, customization: noirConfig, at: 1.0))
  let noirPixel = try #require(
    NSBitmapImageRep(cgImage: noir.image).colorAt(x: 48, y: 48)?.usingColorSpace(.sRGB))
  #expect(abs(noirPixel.redComponent - noirPixel.blueComponent) < 0.03)

  var warmConfig = MirrorCustomization()
  warmConfig.aestheticStyle = .goldenHour
  warmConfig.intensity = 1.0
  warmConfig.warmth = 0.6
  warmConfig.glow = 0.0
  let warm = try #require(processor.render(square: square, customization: warmConfig, at: 2.0))
  let warmPixel = try #require(
    NSBitmapImageRep(cgImage: warm.image).colorAt(x: 48, y: 48)?.usingColorSpace(.sRGB))
  #expect(warmPixel.redComponent > warmPixel.blueComponent + 0.12)
}

@Test @MainActor
func mirrorPageRendersSquarePreviewAndFilterStudioInBothDensities() async throws {
  let suite = "app.arclet.mirror-page.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.mirrorCustomization.faceFilter = .aviator
  workspace.mirrorCustomization.aestheticStyle = .goldenHour

  for (density, size) in [
    (PanelDensity.standard, CGSize(width: 541, height: 180)),
    (PanelDensity.spacious, CGSize(width: 653, height: 240)),
  ] {
    workspace.density = density
    let content = MirrorPage(workspace: workspace, accent: .cyan)
      .frame(width: size.width, height: size.height)
      .foregroundStyle(Ink.text)
      .environment(\.colorScheme, .dark)
      .environment(\.notchSnapshot, true)
      .environment(\.notchWindowGlassEnabled, false)
    let bitmap = try await renderNotchWidget(content, size: size)
    #expect(bitmap.size == size)
  }
}

@Test
func classicFaceFiltersRenderAlignedAtEyeLandmarks() throws {
  let square = CIImage(color: CIColor(red: 0.9, green: 0.9, blue: 0.9, alpha: 1))
    .cropped(to: CGRect(x: 0, y: 0, width: 200, height: 200))
  let pose = TrackedFacePose(
    boundingBox: CGRect(x: 0.25, y: 0.25, width: 0.50, height: 0.50),
    leftEyeCenter: CGPoint(x: 0.38, y: 0.55),
    rightEyeCenter: CGPoint(x: 0.62, y: 0.55),
    noseBridge: CGPoint(x: 0.50, y: 0.50),
    mouthCenter: CGPoint(x: 0.50, y: 0.35),
    roll: 0,
    yaw: 0)
  let processor = MirrorFrameProcessor()

  for filter in MirrorFaceFilter.allCases where filter != .none {
    var config = MirrorCustomization()
    config.faceFilter = filter
    config.intensity = 1.0
    config.glow = 0.0
    let image = try #require(processor.render(square: square, pose: pose, customization: config))
    let rep = NSBitmapImageRep(cgImage: image)
    let corner = try #require(rep.colorAt(x: 8, y: 8)?.usingColorSpace(.sRGB))
    let leftEyePixel = try #require(rep.colorAt(x: 76, y: 90)?.usingColorSpace(.sRGB))
    let rightEyePixel = try #require(rep.colorAt(x: 124, y: 90)?.usingColorSpace(.sRGB))
    if filter == .studioHalo {
      #expect(corner.redComponent < leftEyePixel.redComponent)
    } else {
      let delta =
        abs(leftEyePixel.redComponent - corner.redComponent)
        + abs(leftEyePixel.greenComponent - corner.greenComponent)
        + abs(leftEyePixel.blueComponent - corner.blueComponent)
      #expect(delta > 0.02)
      #expect(abs(leftEyePixel.blueComponent - rightEyePixel.blueComponent) < 0.15)
    }
  }
}
