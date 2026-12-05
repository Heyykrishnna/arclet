import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
@preconcurrency import Vision

enum MirrorFaceFilter: String, CaseIterable, Codable, Identifiable, Sendable {
  case none = "Clean"
  case wayfarer = "Wayfarer"
  case aviator = "Aviator"
  case roundWire = "Round"
  case holoVisor = "Visor"
  case studioHalo = "Halo"

  var id: Self { self }

  var icon: String {
    switch self {
    case .none: "face.smiling"
    case .wayfarer: "eyeglasses"
    case .aviator: "sunglasses"
    case .roundWire: "circle.grid.2x1"
    case .holoVisor: "visionpro"
    case .studioHalo: "light.max"
    }
  }
}

enum MirrorAestheticStyle: String, CaseIterable, Codable, Identifiable, Sendable {
  case natural = "Natural"
  case studioSoft = "Studio"
  case goldenHour = "Golden"
  case fujiFilm = "Fuji"
  case dreamyBloom = "Dreamy"
  case filmNoir = "Noir"
  case nordicCool = "Nordic"
  case cyberNeon = "Neon"

  var id: Self { self }
}

struct MirrorCustomization: Codable, Equatable, Sendable {
  var faceFilter: MirrorFaceFilter = .none
  var aestheticStyle: MirrorAestheticStyle = .natural
  var intensity: Double = 0.75
  var warmth: Double = 0.0
  var glow: Double = 0.2
  var mirrorHorizontally: Bool = true

  var isDefault: Bool {
    self == Self()
  }

  mutating func reset() {
    let flip = mirrorHorizontally
    self = Self()
    mirrorHorizontally = flip
  }
}

struct TrackedFacePose: Equatable, Sendable {
  var boundingBox: CGRect
  var leftEyeCenter: CGPoint
  var rightEyeCenter: CGPoint
  var noseBridge: CGPoint
  var mouthCenter: CGPoint
  var roll: CGFloat
  var yaw: CGFloat

  var eyeMidpoint: CGPoint {
    CGPoint(
      x: (leftEyeCenter.x + rightEyeCenter.x) / 2,
      y: (leftEyeCenter.y + rightEyeCenter.y) / 2)
  }

  var interEyeDistance: CGFloat {
    hypot(rightEyeCenter.x - leftEyeCenter.x, rightEyeCenter.y - leftEyeCenter.y)
  }

  static func extract(from observation: VNFaceObservation) -> TrackedFacePose? {
    let box = observation.boundingBox
    guard box.width > 0.02, box.height > 0.02 else { return nil }
    let landmarks = observation.landmarks
    let firstEye = landmarks?.leftEye.flatMap { centroid(of: $0, in: box) }
    let secondEye = landmarks?.rightEye.flatMap { centroid(of: $0, in: box) }

    let rawLeft: CGPoint
    let rawRight: CGPoint
    if let firstEye, let secondEye {
      if firstEye.x <= secondEye.x {
        rawLeft = firstEye
        rawRight = secondEye
      } else {
        rawLeft = secondEye
        rawRight = firstEye
      }
    } else {
      rawLeft = CGPoint(x: box.minX + box.width * 0.34, y: box.minY + box.height * 0.62)
      rawRight = CGPoint(x: box.minX + box.width * 0.66, y: box.minY + box.height * 0.62)
    }

    let eyeDistance = max(0.02, hypot(rawRight.x - rawLeft.x, rawRight.y - rawLeft.y))
    let eyeMid = CGPoint(x: (rawLeft.x + rawRight.x) / 2, y: (rawLeft.y + rawRight.y) / 2)
    let roll = atan2(rawRight.y - rawLeft.y, rawRight.x - rawLeft.x)

    let noseBridge: CGPoint =
      if let crest = landmarks?.noseCrest, let top = crest.normalizedPoints.first {
        imagePoint(top, in: box)
      } else if let nose = landmarks?.nose, let center = centroid(of: nose, in: box) {
        center
      } else {
        CGPoint(x: eyeMid.x, y: eyeMid.y - eyeDistance * 0.14)
      }

    let mouthCenter: CGPoint =
      if let outerLips = landmarks?.outerLips, let center = centroid(of: outerLips, in: box) {
        center
      } else {
        CGPoint(x: eyeMid.x, y: box.minY + box.height * 0.28)
      }

    let rawYaw = (noseBridge.x - eyeMid.x) / max(0.02, eyeDistance * 0.55)
    let yaw = min(0.72, max(-0.72, rawYaw))

    return TrackedFacePose(
      boundingBox: box,
      leftEyeCenter: rawLeft,
      rightEyeCenter: rawRight,
      noseBridge: noseBridge,
      mouthCenter: mouthCenter,
      roll: roll,
      yaw: yaw)
  }

  private static func imagePoint(_ point: CGPoint, in box: CGRect) -> CGPoint {
    CGPoint(x: box.minX + point.x * box.width, y: box.minY + point.y * box.height)
  }

  private static func centroid(of region: VNFaceLandmarkRegion2D, in box: CGRect) -> CGPoint? {
    let points = region.normalizedPoints
    guard !points.isEmpty else { return nil }
    var sumX: CGFloat = 0
    var sumY: CGFloat = 0
    for point in points {
      sumX += point.x
      sumY += point.y
    }
    let count = CGFloat(points.count)
    return imagePoint(CGPoint(x: sumX / count, y: sumY / count), in: box)
  }
}

struct FacePoseSmoother: Sendable {
  private(set) var current: TrackedFacePose?
  private var lastSeenAt: TimeInterval = 0
  private let holdDuration: TimeInterval = 0.25

  mutating func update(with observation: TrackedFacePose?, at timestamp: TimeInterval)
    -> TrackedFacePose?
  {
    guard let observation else {
      if let current, timestamp - lastSeenAt <= holdDuration {
        return current
      }
      current = nil
      return nil
    }
    lastSeenAt = timestamp
    guard let previous = current else {
      current = observation
      return observation
    }
    let delta = hypot(
      observation.eyeMidpoint.x - previous.eyeMidpoint.x,
      observation.eyeMidpoint.y - previous.eyeMidpoint.y)
    let factor: CGFloat = delta > 0.03 ? 0.45 : 0.26
    let smoothed = TrackedFacePose(
      boundingBox: lerp(previous.boundingBox, observation.boundingBox, factor),
      leftEyeCenter: lerp(previous.leftEyeCenter, observation.leftEyeCenter, factor),
      rightEyeCenter: lerp(previous.rightEyeCenter, observation.rightEyeCenter, factor),
      noseBridge: lerp(previous.noseBridge, observation.noseBridge, factor),
      mouthCenter: lerp(previous.mouthCenter, observation.mouthCenter, factor),
      roll: lerpAngle(previous.roll, observation.roll, factor),
      yaw: lerp(previous.yaw, observation.yaw, factor))
    current = smoothed
    return smoothed
  }

  mutating func reset() {
    current = nil
    lastSeenAt = 0
  }

  private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
    a + (b - a) * t
  }

  private func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    CGPoint(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t))
  }

  private func lerp(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
    CGRect(
      x: lerp(a.minX, b.minX, t),
      y: lerp(a.minY, b.minY, t),
      width: lerp(a.width, b.width, t),
      height: lerp(a.height, b.height, t))
  }

  private func lerpAngle(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
    var diff = b - a
    while diff > .pi { diff -= 2 * .pi }
    while diff < -.pi { diff += 2 * .pi }
    return a + diff * t
  }
}

final class MirrorFrameProcessor: @unchecked Sendable {
  private let ciContext = CIContext(options: [.cacheIntermediates: false])
  private let sequenceHandler = VNSequenceRequestHandler()
  private var smoother = FacePoseSmoother()

  static func squareMirrorImage(from raw: CIImage, mirrorHorizontally: Bool) -> CIImage {
    let extent = raw.extent
    guard extent.width > 1, extent.height > 1 else { return raw }
    let normalized = raw.transformed(
      by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
    let oriented: CIImage =
      if mirrorHorizontally {
        normalized.transformed(
          by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -extent.width, y: 0))
      } else {
        normalized
      }
    let side = floor(min(extent.width, extent.height))
    let cropX = floor((extent.width - side) / 2)
    let cropY = floor((extent.height - side) / 2)
    let cropped = oriented.cropped(to: CGRect(x: cropX, y: cropY, width: side, height: side))
    return cropped.transformed(by: CGAffineTransform(translationX: -cropX, y: -cropY))
  }

  func reset() {
    smoother.reset()
  }

  func process(
    pixelBuffer: CVPixelBuffer,
    customization: MirrorCustomization,
    at timestamp: TimeInterval
  ) -> (image: CGImage, faceDetected: Bool)? {
    let raw = CIImage(cvPixelBuffer: pixelBuffer)
    let square = Self.squareMirrorImage(
      from: raw, mirrorHorizontally: customization.mirrorHorizontally)
    return render(square: square, customization: customization, at: timestamp)
  }

  func render(
    square: CIImage,
    customization: MirrorCustomization,
    at timestamp: TimeInterval
  ) -> (image: CGImage, faceDetected: Bool)? {
    let pose = detectPose(in: square, at: timestamp)
    guard let cgImage = render(square: square, pose: pose, customization: customization) else {
      return nil
    }
    return (cgImage, pose != nil)
  }

  func render(
    square: CIImage,
    pose: TrackedFacePose?,
    customization: MirrorCustomization
  ) -> CGImage? {
    let extent = square.extent
    guard extent.width > 1, extent.height > 1 else { return nil }

    var output = square

    if customization.faceFilter == .studioHalo, let pose {
      output = applyStudioHalo(to: output, pose: pose, extent: extent)
    }

    output = applyAesthetic(
      style: customization.aestheticStyle,
      intensity: customization.intensity,
      warmth: customization.warmth,
      glow: customization.glow,
      to: output,
      extent: extent)

    if customization.faceFilter != .none, let pose {
      if let overlay = renderFaceOverlay(
        filter: customization.faceFilter,
        pose: pose,
        size: extent.size,
        intensity: customization.intensity)
      {
        output = overlay.composited(over: output).cropped(to: extent)
      }
    }

    return ciContext.createCGImage(output, from: extent)
  }

  private func detectPose(in square: CIImage, at timestamp: TimeInterval) -> TrackedFacePose? {
    let request = VNDetectFaceLandmarksRequest()
    do {
      try sequenceHandler.perform([request], on: square, orientation: .up)
    } catch {
      return smoother.update(with: nil, at: timestamp)
    }
    let primary = request.results?.max {
      $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height
    }
    let extracted = primary.flatMap(TrackedFacePose.extract(from:))
    return smoother.update(with: extracted, at: timestamp)
  }

  private func applyStudioHalo(to image: CIImage, pose: TrackedFacePose, extent: CGRect) -> CIImage
  {
    let center = CGPoint(
      x: pose.boundingBox.midX * extent.width,
      y: pose.boundingBox.midY * extent.height)
    let radius = max(extent.width, extent.height) * max(0.30, pose.boundingBox.height * 0.72)
    let vignette = CIFilter.vignetteEffect()
    vignette.inputImage = image
    vignette.center = center
    vignette.radius = Float(radius)
    vignette.intensity = 0.36
    vignette.falloff = 0.65
    return vignette.outputImage?.cropped(to: extent) ?? image
  }

  private func applyAesthetic(
    style: MirrorAestheticStyle,
    intensity: Double,
    warmth: Double,
    glow: Double,
    to image: CIImage,
    extent: CGRect
  ) -> CIImage {
    var result = image
    let amount = min(1, max(0, intensity))

    if abs(warmth) > 0.01 {
      let temp = CIFilter.temperatureAndTint()
      temp.inputImage = result
      temp.neutral = CIVector(x: 6_500 + warmth * 1_400, y: warmth * 8)
      temp.targetNeutral = CIVector(x: 6_500, y: 0)
      if let adjusted = temp.outputImage { result = adjusted.cropped(to: extent) }
    }

    if style != .natural, amount > 0.01 {
      let styled = styledImage(for: style, input: result, extent: extent)
      result = blend(base: result, top: styled, alpha: amount, extent: extent)
    }

    let clampedGlow = min(1, max(0, glow))
    if clampedGlow > 0.01 {
      let bloom = CIFilter.bloom()
      bloom.inputImage = result
      bloom.radius = Float(6 + clampedGlow * 8)
      bloom.intensity = Float(clampedGlow * 0.42)
      if let bloomed = bloom.outputImage?.cropped(to: extent) {
        result = bloomed
      }
      let vignette = CIFilter.vignette()
      vignette.inputImage = result
      vignette.intensity = Float(clampedGlow * 0.55)
      vignette.radius = 1.65
      if let framed = vignette.outputImage?.cropped(to: extent) {
        result = framed
      }
    }

    return result.cropped(to: extent)
  }

  private func styledImage(for style: MirrorAestheticStyle, input: CIImage, extent: CGRect)
    -> CIImage
  {
    switch style {
    case .natural:
      return input
    case .studioSoft:
      let shadows = CIFilter.highlightShadowAdjust()
      shadows.inputImage = input
      shadows.shadowAmount = 0.18
      shadows.highlightAmount = 0.92
      var out = shadows.outputImage ?? input
      let controls = CIFilter.colorControls()
      controls.inputImage = out
      controls.brightness = 0.03
      controls.contrast = 1.03
      controls.saturation = 1.04
      out = controls.outputImage ?? out
      let bloom = CIFilter.bloom()
      bloom.inputImage = out
      bloom.radius = 7
      bloom.intensity = 0.25
      return (bloom.outputImage ?? out).cropped(to: extent)
    case .goldenHour:
      let temp = CIFilter.temperatureAndTint()
      temp.inputImage = input
      temp.neutral = CIVector(x: 7_750, y: 12)
      temp.targetNeutral = CIVector(x: 6_500, y: 0)
      var out = temp.outputImage ?? input
      let vibrance = CIFilter.vibrance()
      vibrance.inputImage = out
      vibrance.amount = 0.34
      out = vibrance.outputImage ?? out
      let bloom = CIFilter.bloom()
      bloom.inputImage = out
      bloom.radius = 9
      bloom.intensity = 0.32
      return (bloom.outputImage ?? out).cropped(to: extent)
    case .fujiFilm:
      let chrome = CIFilter.photoEffectChrome()
      chrome.inputImage = input
      let out = chrome.outputImage ?? input
      let controls = CIFilter.colorControls()
      controls.inputImage = out
      controls.contrast = 1.06
      controls.saturation = 1.08
      return (controls.outputImage ?? out).cropped(to: extent)
    case .dreamyBloom:
      let bloom = CIFilter.bloom()
      bloom.inputImage = input
      bloom.radius = 12
      bloom.intensity = 0.65
      let out = bloom.outputImage ?? input
      let controls = CIFilter.colorControls()
      controls.inputImage = out
      controls.brightness = 0.045
      controls.contrast = 0.95
      controls.saturation = 0.94
      return (controls.outputImage ?? out).cropped(to: extent)
    case .filmNoir:
      let noir = CIFilter.photoEffectNoir()
      noir.inputImage = input
      let out = noir.outputImage ?? input
      let controls = CIFilter.colorControls()
      controls.inputImage = out
      controls.contrast = 1.15
      controls.brightness = -0.02
      return (controls.outputImage ?? out).cropped(to: extent)
    case .nordicCool:
      let fade = CIFilter.photoEffectFade()
      fade.inputImage = input
      let out = fade.outputImage ?? input
      let temp = CIFilter.temperatureAndTint()
      temp.inputImage = out
      temp.neutral = CIVector(x: 5_400, y: -4)
      temp.targetNeutral = CIVector(x: 6_500, y: 0)
      return (temp.outputImage ?? out).cropped(to: extent)
    case .cyberNeon:
      let controls = CIFilter.colorControls()
      controls.inputImage = input
      controls.contrast = 1.18
      controls.saturation = 1.32
      let contrasted = controls.outputImage ?? input
      let matrix = CIFilter.colorMatrix()
      matrix.inputImage = contrasted
      matrix.rVector = CIVector(x: 0.94, y: 0.06, z: 0.16, w: 0)
      matrix.gVector = CIVector(x: 0.02, y: 0.92, z: 0.12, w: 0)
      matrix.bVector = CIVector(x: 0.12, y: 0.18, z: 1.08, w: 0)
      matrix.biasVector = CIVector(x: -0.02, y: 0.01, z: 0.05, w: 0)
      let toned = matrix.outputImage ?? contrasted
      let bloom = CIFilter.bloom()
      bloom.inputImage = toned
      bloom.radius = 8
      bloom.intensity = 0.36
      return (bloom.outputImage ?? toned).cropped(to: extent)
    }
  }

  private func blend(base: CIImage, top: CIImage, alpha: Double, extent: CGRect) -> CIImage {
    let clamped = min(1, max(0, alpha))
    let matrix = CIFilter.colorMatrix()
    matrix.inputImage = top
    matrix.aVector = CIVector(x: 0, y: 0, z: 0, w: clamped)
    guard let translucent = matrix.outputImage else { return base }
    return translucent.composited(over: base).cropped(to: extent)
  }

  private func renderFaceOverlay(
    filter: MirrorFaceFilter,
    pose: TrackedFacePose,
    size: CGSize,
    intensity: Double
  ) -> CIImage? {
    let width = max(1, Int(size.width.rounded()))
    let height = max(1, Int(size.height.rounded()))
    guard
      let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }

    let w = CGFloat(width)
    let h = CGFloat(height)
    let eyeMid = CGPoint(x: pose.eyeMidpoint.x * w, y: pose.eyeMidpoint.y * h)
    let eyeDistance = pose.interEyeDistance * w
    let yawScale = max(0.68, 1 - abs(pose.yaw) * 0.42)
    let alpha = min(1, max(0.25, intensity))

    context.saveGState()
    context.translateBy(x: eyeMid.x, y: eyeMid.y)
    context.rotate(by: pose.roll)
    context.scaleBy(x: yawScale, y: 1)

    switch filter {
    case .none:
      break
    case .wayfarer:
      drawWayfarer(in: context, eyeDistance: eyeDistance, yaw: pose.yaw, alpha: alpha)
    case .aviator:
      drawAviator(in: context, eyeDistance: eyeDistance, yaw: pose.yaw, alpha: alpha)
    case .roundWire:
      drawRoundWire(in: context, eyeDistance: eyeDistance, alpha: alpha)
    case .holoVisor:
      drawHoloVisor(in: context, eyeDistance: eyeDistance, alpha: alpha)
    case .studioHalo:
      drawStudioHaloRing(in: context, eyeDistance: eyeDistance, alpha: alpha)
    }

    context.restoreGState()
    guard let image = context.makeImage() else { return nil }
    return CIImage(cgImage: image)
  }

  private func drawWayfarer(in ctx: CGContext, eyeDistance: CGFloat, yaw: CGFloat, alpha: CGFloat) {
    let lensW = eyeDistance * 0.78
    let lensH = eyeDistance * 0.56
    let gap = eyeDistance * 0.24
    let offset = gap / 2 + lensW / 2

    let leftRect = CGRect(x: -offset - lensW / 2, y: -lensH * 0.52, width: lensW, height: lensH)
    let rightRect = CGRect(x: offset - lensW / 2, y: -lensH * 0.52, width: lensW, height: lensH)

    for rect in [leftRect, rightRect] {
      let lens = wayfarerLensPath(in: rect)
      ctx.saveGState()
      ctx.addPath(lens)
      ctx.clip()
      let colors = [
        CGColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.86 * alpha),
        CGColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 0.72 * alpha),
      ]
      if let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])
      {
        ctx.drawLinearGradient(
          gradient,
          start: CGPoint(x: rect.minX, y: rect.maxY),
          end: CGPoint(x: rect.maxX, y: rect.minY),
          options: [])
      }
      ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.16 * alpha))
      let sheen = CGMutablePath()
      sheen.move(to: CGPoint(x: rect.minX + lensW * 0.12, y: rect.maxY))
      sheen.addLine(to: CGPoint(x: rect.minX + lensW * 0.34, y: rect.maxY))
      sheen.addLine(to: CGPoint(x: rect.minX + lensW * 0.14, y: rect.minY))
      sheen.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
      sheen.closeSubpath()
      ctx.addPath(sheen)
      ctx.fillPath()
      ctx.restoreGState()

      ctx.addPath(lens)
      ctx.setStrokeColor(CGColor(red: 0.07, green: 0.07, blue: 0.09, alpha: alpha))
      ctx.setLineWidth(max(2.2, eyeDistance * 0.095))
      ctx.setLineJoin(.round)
      ctx.strokePath()
    }

    ctx.setStrokeColor(CGColor(red: 0.07, green: 0.07, blue: 0.09, alpha: alpha))
    ctx.setLineWidth(max(2.2, eyeDistance * 0.09))
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: -gap * 0.62, y: lensH * 0.24))
    ctx.addQuadCurve(
      to: CGPoint(x: gap * 0.62, y: lensH * 0.24),
      control: CGPoint(x: 0, y: lensH * 0.34))
    ctx.strokePath()

    ctx.setFillColor(CGColor(red: 0.86, green: 0.88, blue: 0.92, alpha: 0.9 * alpha))
    let rivetW = max(1.8, eyeDistance * 0.055)
    let rivetH = max(1.0, eyeDistance * 0.025)
    ctx.fill(
      CGRect(
        x: leftRect.minX + rivetW * 0.3, y: leftRect.maxY - rivetH * 2.2, width: rivetW,
        height: rivetH))
    ctx.fill(
      CGRect(
        x: rightRect.maxX - rivetW * 1.3, y: rightRect.maxY - rivetH * 2.2, width: rivetW,
        height: rivetH))

    drawTempleArms(
      in: ctx, leftEdge: leftRect.minX, rightEdge: rightRect.maxX, y: leftRect.maxY - lensH * 0.16,
      eyeDistance: eyeDistance, yaw: yaw,
      color: CGColor(red: 0.08, green: 0.08, blue: 0.10, alpha: alpha),
      width: max(2.0, eyeDistance * 0.07))
  }

  private func wayfarerLensPath(in rect: CGRect) -> CGPath {
    let r = min(rect.width, rect.height) * 0.24
    let path = CGMutablePath()
    let topLeft = CGPoint(x: rect.minX, y: rect.maxY)
    let topRight = CGPoint(x: rect.maxX, y: rect.maxY)
    let bottomRight = CGPoint(x: rect.maxX - rect.width * 0.09, y: rect.minY)
    let bottomLeft = CGPoint(x: rect.minX + rect.width * 0.09, y: rect.minY)
    path.move(to: CGPoint(x: rect.midX, y: topLeft.y))
    path.addArc(tangent1End: topRight, tangent2End: bottomRight, radius: r * 0.72)
    path.addArc(tangent1End: bottomRight, tangent2End: bottomLeft, radius: r * 1.35)
    path.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: r * 1.35)
    path.addArc(tangent1End: topLeft, tangent2End: topRight, radius: r * 0.72)
    path.closeSubpath()
    return path
  }

  private func drawAviator(in ctx: CGContext, eyeDistance: CGFloat, yaw: CGFloat, alpha: CGFloat) {
    let lensW = eyeDistance * 0.78
    let lensH = eyeDistance * 0.66
    let gap = eyeDistance * 0.22
    let offset = gap / 2 + lensW / 2
    let gold = CGColor(red: 0.86, green: 0.74, blue: 0.45, alpha: alpha)

    let leftRect = CGRect(x: -offset - lensW / 2, y: -lensH * 0.60, width: lensW, height: lensH)
    let rightRect = CGRect(x: offset - lensW / 2, y: -lensH * 0.60, width: lensW, height: lensH)

    for (index, rect) in [leftRect, rightRect].enumerated() {
      let path = aviatorPath(in: rect, mirrored: index == 1)
      ctx.saveGState()
      ctx.addPath(path)
      ctx.clip()
      let colors = [
        CGColor(red: 0.14, green: 0.22, blue: 0.20, alpha: 0.78 * alpha),
        CGColor(red: 0.36, green: 0.26, blue: 0.14, alpha: 0.42 * alpha),
      ]
      if let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])
      {
        ctx.drawLinearGradient(
          gradient,
          start: CGPoint(x: rect.midX, y: rect.maxY),
          end: CGPoint(x: rect.midX, y: rect.minY),
          options: [])
      }
      ctx.restoreGState()

      ctx.addPath(path)
      ctx.setStrokeColor(gold)
      ctx.setLineWidth(max(1.4, eyeDistance * 0.04))
      ctx.strokePath()
    }

    ctx.setStrokeColor(gold)
    ctx.setLineWidth(max(1.3, eyeDistance * 0.036))
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: -gap * 0.78, y: lensH * 0.34))
    ctx.addLine(to: CGPoint(x: gap * 0.78, y: lensH * 0.34))
    ctx.move(to: CGPoint(x: -gap * 0.56, y: lensH * 0.16))
    ctx.addQuadCurve(
      to: CGPoint(x: gap * 0.56, y: lensH * 0.16),
      control: CGPoint(x: 0, y: lensH * 0.24))
    ctx.strokePath()

    drawTempleArms(
      in: ctx, leftEdge: leftRect.minX, rightEdge: rightRect.maxX, y: lensH * 0.18,
      eyeDistance: eyeDistance, yaw: yaw, color: gold, width: max(1.3, eyeDistance * 0.035))
  }

  private func aviatorPath(in rect: CGRect, mirrored: Bool) -> CGPath {
    let p = CGMutablePath()
    let outerX = mirrored ? rect.maxX : rect.minX
    let innerX = mirrored ? rect.minX : rect.maxX
    p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
    p.addCurve(
      to: CGPoint(x: outerX, y: rect.midY + rect.height * 0.05),
      control1: CGPoint(
        x: mirrored ? rect.maxX - rect.width * 0.12 : rect.minX + rect.width * 0.12, y: rect.maxY),
      control2: CGPoint(x: outerX, y: rect.maxY - rect.height * 0.12))
    p.addCurve(
      to: CGPoint(x: rect.midX + (mirrored ? 1 : -1) * rect.width * 0.08, y: rect.minY),
      control1: CGPoint(x: outerX, y: rect.minY + rect.height * 0.12),
      control2: CGPoint(
        x: mirrored ? rect.maxX - rect.width * 0.15 : rect.minX + rect.width * 0.15, y: rect.minY))
    p.addCurve(
      to: CGPoint(x: innerX, y: rect.midY + rect.height * 0.15),
      control1: CGPoint(x: innerX, y: rect.minY + rect.height * 0.06),
      control2: CGPoint(x: innerX, y: rect.midY - rect.height * 0.08))
    p.addCurve(
      to: CGPoint(x: rect.midX, y: rect.maxY),
      control1: CGPoint(x: innerX, y: rect.maxY - rect.height * 0.04),
      control2: CGPoint(x: rect.midX, y: rect.maxY))
    p.closeSubpath()
    return p
  }

  private func drawRoundWire(in ctx: CGContext, eyeDistance: CGFloat, alpha: CGFloat) {
    let radius = eyeDistance * 0.34
    let offset = eyeDistance * 0.50
    let titanium = CGColor(red: 0.78, green: 0.82, blue: 0.88, alpha: alpha)

    for sign: CGFloat in [-1, 1] {
      let circle = CGRect(
        x: sign * offset - radius, y: -radius, width: radius * 2, height: radius * 2)
      ctx.setFillColor(CGColor(red: 0.76, green: 0.90, blue: 1.0, alpha: 0.09 * alpha))
      ctx.fillEllipse(in: circle)
      ctx.setStrokeColor(titanium)
      ctx.setLineWidth(max(1.3, eyeDistance * 0.036))
      ctx.strokeEllipse(in: circle)
      ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.25 * alpha))
      ctx.setLineWidth(max(1.0, eyeDistance * 0.018))
      ctx.addArc(
        center: CGPoint(x: sign * offset, y: 0), radius: radius * 0.78,
        startAngle: .pi * 0.62, endAngle: .pi * 0.88, clockwise: false)
      ctx.strokePath()
    }

    ctx.setStrokeColor(titanium)
    ctx.setLineWidth(max(1.3, eyeDistance * 0.034))
    ctx.setLineCap(.round)
    let bridgeSpan = offset - radius * 0.95
    ctx.move(to: CGPoint(x: -bridgeSpan, y: radius * 0.12))
    ctx.addQuadCurve(
      to: CGPoint(x: bridgeSpan, y: radius * 0.12),
      control: CGPoint(x: 0, y: radius * 0.34))
    ctx.strokePath()
  }

  private func drawHoloVisor(in ctx: CGContext, eyeDistance: CGFloat, alpha: CGFloat) {
    let totalW = eyeDistance * 1.92
    let h = eyeDistance * 0.54
    let rect = CGRect(x: -totalW / 2, y: -h * 0.48, width: totalW, height: h)

    let path = CGMutablePath()
    path.move(to: CGPoint(x: rect.minX + totalW * 0.08, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.maxX - totalW * 0.08, y: rect.maxY))
    path.addQuadCurve(
      to: CGPoint(x: rect.maxX, y: rect.midY),
      control: CGPoint(x: rect.maxX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.maxX - totalW * 0.10, y: rect.minY + h * 0.08))
    path.addQuadCurve(
      to: CGPoint(x: totalW * 0.10, y: rect.minY),
      control: CGPoint(x: totalW * 0.24, y: rect.minY))
    path.addQuadCurve(
      to: CGPoint(x: -totalW * 0.10, y: rect.minY),
      control: CGPoint(x: 0, y: rect.minY + h * 0.28))
    path.addQuadCurve(
      to: CGPoint(x: rect.minX + totalW * 0.10, y: rect.minY + h * 0.08),
      control: CGPoint(x: -totalW * 0.24, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
    path.addQuadCurve(
      to: CGPoint(x: rect.minX + totalW * 0.08, y: rect.maxY),
      control: CGPoint(x: rect.minX, y: rect.maxY))
    path.closeSubpath()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let colors = [
      CGColor(red: 0.20, green: 0.88, blue: 0.96, alpha: 0.46 * alpha),
      CGColor(red: 0.52, green: 0.44, blue: 0.98, alpha: 0.52 * alpha),
    ]
    if let gradient = CGGradient(
      colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])
    {
      ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: rect.minX, y: rect.maxY),
        end: CGPoint(x: rect.maxX, y: rect.minY),
        options: [])
    }
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.18 * alpha))
    ctx.fill(CGRect(x: rect.minX, y: rect.maxY - h * 0.18, width: totalW, height: h * 0.10))
    ctx.restoreGState()

    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(red: 0.65, green: 0.95, blue: 1.0, alpha: 0.85 * alpha))
    ctx.setLineWidth(max(1.5, eyeDistance * 0.032))
    ctx.strokePath()
  }

  private func drawStudioHaloRing(in ctx: CGContext, eyeDistance: CGFloat, alpha: CGFloat) {
    let radius = eyeDistance * 1.48
    let center = CGPoint(x: 0, y: -eyeDistance * 0.12)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 0.95, blue: 0.86, alpha: 0.26 * alpha))
    ctx.setLineWidth(max(2.0, eyeDistance * 0.045))
    ctx.strokeEllipse(
      in: CGRect(
        x: center.x - radius, y: center.y - radius * 1.12,
        width: radius * 2, height: radius * 2.24))
  }

  private func drawTempleArms(
    in ctx: CGContext, leftEdge: CGFloat, rightEdge: CGFloat, y: CGFloat,
    eyeDistance: CGFloat, yaw: CGFloat, color: CGColor, width: CGFloat
  ) {
    let armLength = eyeDistance * 0.42
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    if yaw > -0.48 {
      let scale = max(0.25, 1 + yaw * 0.9)
      ctx.move(to: CGPoint(x: leftEdge, y: y))
      ctx.addLine(to: CGPoint(x: leftEdge - armLength * scale, y: y + eyeDistance * 0.05))
      ctx.strokePath()
    }
    if yaw < 0.48 {
      let scale = max(0.25, 1 - yaw * 0.9)
      ctx.move(to: CGPoint(x: rightEdge, y: y))
      ctx.addLine(to: CGPoint(x: rightEdge + armLength * scale, y: y + eyeDistance * 0.05))
      ctx.strokePath()
    }
  }
}
