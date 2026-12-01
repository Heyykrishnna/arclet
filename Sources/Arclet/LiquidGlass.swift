import AppKit
import Metal
import QuartzCore
import SwiftUI

enum SystemTheme {
  @MainActor
  static var currentIsDark: Bool {
    if let appearance = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) {
      return appearance == .darkAqua
    }
    if let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") {
      return style.caseInsensitiveCompare("Dark") == .orderedSame
    }
    return true
  }
}

@MainActor
final class SystemThemeObserver {
  private nonisolated(unsafe) var themeToken: NSObjectProtocol?
  private nonisolated(unsafe) var displayToken: NSObjectProtocol?
  private var appearanceObservation: NSKeyValueObservation?
  private let onChange: @MainActor (Bool) -> Void

  init(onChange: @escaping @MainActor (Bool) -> Void) {
    self.onChange = onChange
    themeToken = DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        self?.notify()
      }
    }
    displayToken = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        self?.notify()
      }
    }
    if let app = NSApp {
      appearanceObservation = app.observe(\.effectiveAppearance, options: [.new]) {
        [weak self] _, _ in
        Task { @MainActor in
          self?.notify()
        }
      }
    }
  }

  deinit {
    if let themeToken {
      DistributedNotificationCenter.default().removeObserver(themeToken)
    }
    if let displayToken {
      NSWorkspace.shared.notificationCenter.removeObserver(displayToken)
    }
    appearanceObservation?.invalidate()
  }

  private func notify() {
    onChange(SystemTheme.currentIsDark)
  }
}

struct LiquidGlassParameters: Equatable, Sendable {
  let width: CGFloat
  let height: CGFloat
  let cornerRadius: CGFloat
  let topInset: CGFloat
  let bevelWidth: CGFloat
  let refractionStrength: CGFloat
  let chromaticDispersion: CGFloat
  let fresnelBase: CGFloat
  let fresnelIntensity: CGFloat
  let specularPower: CGFloat
  let specularIntensity: CGFloat
  let tintAlpha: CGFloat
  let isDark: Bool
  let progress: CGFloat

  init(
    width: CGFloat,
    height: CGFloat,
    hardware: Bool,
    progress: Double,
    isDark: Bool,
    finish: Surface
  ) {
    let clamped = min(1, max(0, progress))
    self.width = max(1, width)
    self.height = max(1, height)
    self.progress = clamped
    self.isDark = isDark
    if hardware {
      self.topInset = 7 + 5 * clamped
      self.cornerRadius = 12 + 12 * clamped
    } else {
      self.topInset = 0
      self.cornerRadius = 15 + 7 * clamped
    }
    self.bevelWidth = min(24, max(8, 12 + 10 * clamped))
    switch finish {
    case .frosted:
      self.refractionStrength = 0.82
      self.chromaticDispersion = 0.24
      self.fresnelIntensity = isDark ? 0.42 : 0.60
      self.specularPower = 42
      self.specularIntensity = isDark ? 0.44 : 0.68
      self.tintAlpha = isDark ? 0.40 : 0.42
    case .smoked:
      self.refractionStrength = 0.58
      self.chromaticDispersion = 0.14
      self.fresnelIntensity = isDark ? 0.30 : 0.44
      self.specularPower = 24
      self.specularIntensity = isDark ? 0.28 : 0.48
      self.tintAlpha = isDark ? 0.62 : 0.62
    }
    self.fresnelBase = 0.04
  }
}

private struct LiquidGlassUniforms {
  var resolution: SIMD2<Float>
  var cornerAndBevel: SIMD4<Float>
  var optics: SIMD4<Float>
  var lighting: SIMD4<Float>
}

@MainActor
enum LiquidGlassShaderLibrary {
  static let device: MTLDevice? = MTLCreateSystemDefaultDevice()
  static var isReady: Bool { pipelineState != nil }

  static let pipelineState: MTLRenderPipelineState? = {
    guard let device else { return nil }
    let source = """
      #include <metal_stdlib>
      using namespace metal;

      struct LiquidGlassUniforms {
        float2 resolution;
        float4 cornerAndBevel;
        float4 optics;
        float4 lighting;
      };

      struct VertexOut {
        float4 position [[position]];
        float2 uv;
      };

      vertex VertexOut liquidGlassVertex(uint vid [[vertex_id]]) {
        float2 corners[4] = {
          float2(-1.0, -1.0),
          float2( 1.0, -1.0),
          float2(-1.0,  1.0),
          float2( 1.0,  1.0)
        };
        float2 uvs[4] = {
          float2(0.0, 1.0),
          float2(1.0, 1.0),
          float2(0.0, 0.0),
          float2(1.0, 0.0)
        };
        VertexOut out;
        out.position = float4(corners[vid], 0.0, 1.0);
        out.uv = uvs[vid];
        return out;
      }

      float sdRoundedPanel(float2 p, float2 halfSize, float radius) {
        float2 q = abs(p) - halfSize + float2(radius);
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
      }

      float3 opticalEnvironment(float2 dir, float isDark) {
        float t = clamp(0.5 - dir.y * 0.45 + dir.x * 0.25, 0.0, 1.0);
        if (isDark > 0.5) {
          float3 top = float3(0.42, 0.48, 0.58);
          float3 mid = float3(0.11, 0.14, 0.19);
          float3 bottom = float3(0.24, 0.30, 0.40);
          return mix(mix(bottom, mid, smoothstep(0.0, 0.52, t)), top, smoothstep(0.45, 1.0, t));
        } else {
          float3 top = float3(1.00, 1.00, 1.00);
          float3 mid = float3(0.84, 0.90, 0.96);
          float3 bottom = float3(0.72, 0.80, 0.90);
          return mix(mix(bottom, mid, smoothstep(0.0, 0.52, t)), top, smoothstep(0.45, 1.0, t));
        }
      }

      fragment half4 liquidGlassFragment(
        VertexOut in [[stage_in]],
        constant LiquidGlassUniforms& u [[buffer(0)]]
      ) {
        float2 size = max(u.resolution, float2(1.0));
        float topInset = u.cornerAndBevel.y;
        float radius = clamp(u.cornerAndBevel.x, 2.0, min(size.x, size.y) * 0.48);
        float bevelWidth = max(u.cornerAndBevel.z, 2.0);
        float progress = u.cornerAndBevel.w;

        float refractionStrength = u.optics.x;
        float dispersion = u.optics.y;
        float fresnelBase = u.optics.z;
        float fresnelIntensity = u.optics.w;

        float specPower = u.lighting.x;
        float specIntensity = u.lighting.y;
        float tintAlpha = u.lighting.z;
        float isDark = u.lighting.w;

        float2 p = in.uv * size;
        float2 activeCenter = float2(size.x * 0.5, size.y * 0.5);
        float2 halfSize = float2(max(4.0, size.x * 0.5 - topInset), size.y * 0.5);
        float2 local = p - activeCenter;

        float d = sdRoundedPanel(local, halfSize, radius);
        if (d > 0.5) {
          return half4(0.0);
        }

        float eps = 1.0;
        float dx = sdRoundedPanel(local + float2(eps, 0.0), halfSize, radius)
          - sdRoundedPanel(local - float2(eps, 0.0), halfSize, radius);
        float dy = sdRoundedPanel(local + float2(0.0, eps), halfSize, radius)
          - sdRoundedPanel(local - float2(0.0, eps), halfSize, radius);
        float2 n2 = normalize(float2(dx, dy) + float2(1e-5));

        float inward = clamp(-d / bevelWidth, 0.0, 1.0);
        float lensProfile = pow(1.0 - inward, 2.25);
        float slope = mix(0.04, 0.86 * refractionStrength, lensProfile);
        float3 normal = normalize(float3(n2.x * slope, n2.y * slope, sqrt(max(0.002, 1.0 - slope * slope))));

        float3 viewDir = float3(0.0, 0.0, 1.0);
        float etaG = 1.0 / 1.49;
        float etaR = etaG * (1.0 - dispersion * 0.09);
        float etaB = etaG * (1.0 + dispersion * 0.11);

        float3 refrR = refract(-viewDir, normal, etaR);
        float3 refrG = refract(-viewDir, normal, etaG);
        float3 refrB = refract(-viewDir, normal, etaB);

        float2 uvBias = in.uv - 0.5;
        float envR = opticalEnvironment(uvBias + refrR.xy * 1.45, isDark).r;
        float envG = opticalEnvironment(uvBias + refrG.xy * 1.45, isDark).g;
        float envB = opticalEnvironment(uvBias + refrB.xy * 1.45, isDark).b;
        float3 refractedColor = float3(envR, envG, envB);

        float chromaticBand = smoothstep(0.0, 0.72, lensProfile) * (1.0 - smoothstep(0.88, 1.0, lensProfile));
        float3 chromaticTint = float3(
          envR - envG,
          0.0,
          envB - envG
        ) * (dispersion * 1.35 * chromaticBand);

        float ndv = clamp(normal.z, 0.0, 1.0);
        float fresnel = fresnelBase + (1.0 - fresnelBase) * pow(1.0 - ndv, 5.0);

        float3 keyLight = normalize(float3(-0.46, -0.78, 0.42));
        float3 rimLight = normalize(float3(0.54, 0.74, 0.40));
        float3 halfKey = normalize(keyLight + viewDir);
        float3 halfRim = normalize(rimLight + viewDir);

        float specKey = pow(clamp(dot(normal, halfKey), 0.0, 1.0), specPower);
        float specRim = pow(clamp(dot(normal, halfRim), 0.0, 1.0), specPower * 0.65);

        float3 baseBody = isDark > 0.5
          ? float3(0.055, 0.068, 0.092)
          : float3(0.96, 0.975, 0.992);

        float verticalDepth = smoothstep(0.0, 1.0, in.uv.y);
        float3 ambientBody = mix(baseBody, refractedColor, 0.22 + 0.18 * lensProfile);
        if (isDark > 0.5) {
          ambientBody *= mix(1.08, 0.88, verticalDepth);
        } else {
          ambientBody *= mix(1.02, 0.96, verticalDepth);
        }

        float3 highlightColor = isDark > 0.5
          ? float3(0.86, 0.92, 1.0)
          : float3(1.0, 1.0, 1.0);

        float causticArc = smoothstep(bevelWidth * 1.6, 0.0, -d) * clamp(0.45 - local.y / size.y, 0.0, 1.0);
        float innerRimShadow = smoothstep(10.0, 0.0, -d) * (isDark > 0.5 ? 0.16 : 0.05);

        float3 color = ambientBody * tintAlpha;
        color += refractedColor * fresnel * fresnelIntensity * (0.65 + 0.35 * progress);
        color += chromaticTint;
        color += highlightColor * (specKey * specIntensity + specRim * specIntensity * 0.35);
        color += highlightColor * causticArc * (isDark > 0.5 ? 0.08 : 0.16);
        color *= (1.0 - innerRimShadow);

        float edgeAlpha = clamp(fresnel * fresnelIntensity * 0.65 + (specKey + specRim) * 0.32, 0.0, 0.55);
        float outAlpha = clamp((tintAlpha + edgeAlpha) * smoothstep(0.5, -0.75, d) * progress, 0.0, 0.96);
        color = clamp(color, 0.0, 1.0);
        return half4(half3(color * outAlpha), half(outAlpha));
      }
      """
    guard let library = try? device.makeLibrary(source: source, options: nil),
      let vertex = library.makeFunction(name: "liquidGlassVertex"),
      let fragment = library.makeFunction(name: "liquidGlassFragment")
    else { return nil }
    let descriptor = MTLRenderPipelineDescriptor()
    descriptor.vertexFunction = vertex
    descriptor.fragmentFunction = fragment
    descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
    descriptor.colorAttachments[0].isBlendingEnabled = false
    return try? device.makeRenderPipelineState(descriptor: descriptor)
  }()

  static let commandQueue: MTLCommandQueue? = device?.makeCommandQueue()
}

final class LiquidGlassMetalHostView: NSView {
  private var parameters: LiquidGlassParameters
  private let metalLayer = CAMetalLayer()

  init(parameters: LiquidGlassParameters) {
    self.parameters = parameters
    super.init(frame: .zero)
    wantsLayer = true
    layer = metalLayer
    metalLayer.device = LiquidGlassShaderLibrary.device
    metalLayer.pixelFormat = .bgra8Unorm
    metalLayer.framebufferOnly = true
    metalLayer.isOpaque = false
    metalLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    metalLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    render()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    render()
  }

  func update(parameters: LiquidGlassParameters) {
    guard self.parameters != parameters else { return }
    self.parameters = parameters
    render()
  }

  private func render() {
    guard bounds.width > 0, bounds.height > 0,
      let pipeline = LiquidGlassShaderLibrary.pipelineState,
      let queue = LiquidGlassShaderLibrary.commandQueue
    else { return }
    let scale = max(1, metalLayer.contentsScale)
    metalLayer.drawableSize = CGSize(
      width: max(1, (bounds.width * scale).rounded()),
      height: max(1, (bounds.height * scale).rounded())
    )
    guard let drawable = metalLayer.nextDrawable(),
      let commandBuffer = queue.makeCommandBuffer()
    else { return }
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = drawable.texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
    pass.colorAttachments[0].storeAction = .store
    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    var uniforms = LiquidGlassUniforms(
      resolution: SIMD2(Float(parameters.width), Float(parameters.height)),
      cornerAndBevel: SIMD4(
        Float(parameters.cornerRadius),
        Float(parameters.topInset),
        Float(parameters.bevelWidth),
        Float(parameters.progress)
      ),
      optics: SIMD4(
        Float(parameters.refractionStrength),
        Float(parameters.chromaticDispersion),
        Float(parameters.fresnelBase),
        Float(parameters.fresnelIntensity)
      ),
      lighting: SIMD4(
        Float(parameters.specularPower),
        Float(parameters.specularIntensity),
        Float(parameters.tintAlpha),
        parameters.isDark ? 1.0 : 0.0
      )
    )
    encoder.setRenderPipelineState(pipeline)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<LiquidGlassUniforms>.stride, index: 0)
    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    encoder.endEncoding()
    commandBuffer.present(drawable)
    commandBuffer.commit()
  }
}

struct LiquidGlassOpticalView: NSViewRepresentable {
  let parameters: LiquidGlassParameters

  func makeNSView(context: Context) -> LiquidGlassMetalHostView {
    LiquidGlassMetalHostView(parameters: parameters)
  }

  func updateNSView(_ nsView: LiquidGlassMetalHostView, context: Context) {
    nsView.update(parameters: parameters)
  }
}

struct WindowBackdropBlur: NSViewRepresentable {
  let isDark: Bool
  let finish: Surface

  private var material: NSVisualEffectView.Material {
    switch (isDark, finish) {
    case (true, .frosted): .hudWindow
    case (true, .smoked): .underWindowBackground
    case (false, .frosted): .popover
    case (false, .smoked): .headerView
    }
  }

  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.blendingMode = .behindWindow
    view.state = .active
    view.material = material
    view.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    return view
  }

  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
    nsView.blendingMode = .behindWindow
    nsView.state = .active
    nsView.material = material
    nsView.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
  }
}

struct LiquidGlassBackdrop: View {
  let width: CGFloat
  let height: CGFloat
  let hardware: Bool
  let progress: Double
  let isDark: Bool
  let reducedTransparency: Bool
  @Environment(\.notchWindowGlassEnabled) private var effectsEnabled
  @Environment(\.notchGlassFinish) private var finish
  @Environment(\.notchSnapshot) private var snapshot

  private var parameters: LiquidGlassParameters {
    LiquidGlassParameters(
      width: width, height: height, hardware: hardware, progress: progress, isDark: isDark,
      finish: finish)
  }

  var body: some View {
    let shell = ShellShape(hardware: hardware, progress: min(1, max(0, progress)))
    ZStack(alignment: .top) {
      if effectsEnabled && !reducedTransparency && !snapshot {
        WindowBackdropBlur(isDark: isDark, finish: finish)
          .opacity(progress)
      } else {
        fallbackSurface
          .opacity(progress)
      }

      if effectsEnabled && !reducedTransparency && !snapshot
        && LiquidGlassShaderLibrary.pipelineState != nil
      {
        LiquidGlassOpticalView(parameters: parameters)
          .frame(width: width, height: height)
      } else {
        opticalSheenFallback
          .opacity(progress)
      }

      if #available(macOS 26, *), effectsEnabled && !reducedTransparency && !snapshot {
        Color.clear
          .frame(width: width, height: height)
          .glassEffect(
            (finish == .smoked ? Glass.regular : .clear).tint(
              isDark
                ? Color(red: 0.07, green: 0.09, blue: 0.12)
                  .opacity(finish == .frosted ? 0.18 : 0.30)
                : Color.white.opacity(finish == .frosted ? 0.16 : 0.30)
            ),
            in: shell
          )
          .opacity(progress)
      }

      if hardware {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .fill(Color.black)
          .frame(width: 168, height: 14)
      }
    }
    .frame(width: width, height: height)
    .accessibilityHidden(true)
  }

  private var fallbackSurface: some View {
    LinearGradient(
      colors: isDark
        ? [
          Color(red: 0.12, green: 0.14, blue: 0.18).opacity(parameters.tintAlpha + 0.42),
          Color(red: 0.06, green: 0.075, blue: 0.105).opacity(parameters.tintAlpha + 0.46),
        ]
        : [
          Color(red: 0.94, green: 0.96, blue: 0.99).opacity(parameters.tintAlpha + 0.44),
          Color(red: 0.85, green: 0.90, blue: 0.95).opacity(parameters.tintAlpha + 0.48),
        ],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }

  private var opticalSheenFallback: some View {
    ZStack {
      LinearGradient(
        colors: isDark
          ? [
            Color.white.opacity(0.11),
            Color.clear,
            Color(red: 0.56, green: 0.72, blue: 0.95).opacity(0.08),
          ]
          : [
            Color.white.opacity(0.56),
            Color.clear,
            Color(red: 0.65, green: 0.80, blue: 0.96).opacity(0.24),
          ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
      RadialGradient(
        colors: [
          Color.white.opacity(isDark ? 0.08 : 0.34),
          Color.clear,
        ],
        center: .topLeading,
        startRadius: 12,
        endRadius: max(width, height) * 0.75
      )
    }
  }
}
