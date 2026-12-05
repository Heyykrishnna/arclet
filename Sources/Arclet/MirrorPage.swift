import SwiftUI

struct MirrorPage: View {
  @Bindable var workspace: Workspace
  let accent: Color
  @Environment(\.notchFeedback) private var feedback

  private var camera: CameraController { workspace.mirror }

  var body: some View {
    HStack(alignment: .top, spacing: 11) {
      squarePreview
      studioControls
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var squarePreview: some View {
    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    return ZStack {
      shape.fill(Ink.field)
      if camera.running {
        if camera.frame != nil {
          CameraPreview(frame: camera.frame)
        } else {
          ProgressView().controlSize(.small)
        }
      } else if camera.loading {
        VStack(spacing: 6) {
          ProgressView().controlSize(.small)
          Text("Starting…")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Ink.secondary)
        }
      } else {
        VStack(spacing: 8) {
          Image(systemName: "person.crop.square")
            .font(.system(size: 24, weight: .light))
            .foregroundStyle(Ink.secondary)
          if let message = camera.message {
            Text(message)
              .font(.system(size: 10))
              .foregroundStyle(Ink.secondary)
              .multilineTextAlignment(.center)
              .padding(.horizontal, 10)
          }
          ActionButton(title: "Start mirror", icon: "video", tint: accent) {
            workspace.pinned = true
            camera.start()
          }
        }
        .padding(8)
      }
    }
    .aspectRatio(1, contentMode: .fit)
    .frame(maxHeight: .infinity)
    .clipShape(shape)
    .overlay {
      shape.strokeBorder(Ink.line).allowsHitTesting(false)
    }
    .accessibilityLabel("Mirrored square camera preview")
  }

  private var studioControls: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 9) {
        picksRow
        aestheticRow
        slidersSection
      }
      .padding(.horizontal, 4)
      .padding(.vertical, 2)
    }
    .scrollIndicators(.hidden)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var mirrorActions: some View {
    HStack(spacing: 5) {
      GlyphButton(
        icon: "arrow.left.and.right",
        title: workspace.mirrorCustomization.mirrorHorizontally
          ? "Mirror flipped horizontally" : "True camera orientation",
        color: workspace.mirrorCustomization.mirrorHorizontally ? accent : Ink.secondary,
        size: 21
      ) {
        workspace.mirrorCustomization.mirrorHorizontally.toggle()
        feedback(.selection)
      }
      .accessibilityAddTraits(
        workspace.mirrorCustomization.mirrorHorizontally ? .isSelected : [])

      if !workspace.mirrorCustomization.isDefault {
        GlyphButton(icon: "arrow.counterclockwise", title: "Reset mirror filters", size: 21) {
          workspace.mirrorCustomization.reset()
          feedback(.snap)
        }
      }

      if camera.running {
        GlyphButton(icon: "stop.fill", title: "Stop camera", color: accent, size: 21) {
          camera.stop()
        }
      }
    }
  }

  private var picksRow: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 6) {
        sectionTitle("Built-in picks", detail: "Face-aligned")
        Spacer(minLength: 4)
        mirrorActions
      }
      ScrollView(.horizontal) {
        HStack(spacing: 5) {
          ForEach(MirrorFaceFilter.allCases) { item in
            let selected = workspace.mirrorCustomization.faceFilter == item
            Button {
              guard workspace.mirrorCustomization.faceFilter != item else { return }
              workspace.mirrorCustomization.faceFilter = item
              feedback(.selection)
            } label: {
              HStack(spacing: 4) {
                Image(systemName: item.icon)
                  .font(.system(size: 10, weight: .medium))
                Text(item.rawValue)
                  .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
              }
              .foregroundStyle(selected ? accent : Ink.secondary)
              .padding(.horizontal, 8)
              .frame(height: 24)
              .contentShape(Rectangle())
            }
            .buttonStyle(
              SurfaceButton(selected: selected, accent: accent, radius: 7, restingGlass: false)
            )
            .accessibilityAddTraits(selected ? .isSelected : [])
          }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 2)
      }
      .scrollIndicators(.hidden)
    }
  }

  private var aestheticRow: some View {
    VStack(alignment: .leading, spacing: 4) {
      sectionTitle("Aesthetic styles", detail: "Mood & light")
      ScrollView(.horizontal) {
        HStack(spacing: 5) {
          ForEach(MirrorAestheticStyle.allCases) { style in
            let selected = workspace.mirrorCustomization.aestheticStyle == style
            Button {
              guard workspace.mirrorCustomization.aestheticStyle != style else { return }
              workspace.mirrorCustomization.aestheticStyle = style
              feedback(.selection)
            } label: {
              HStack(spacing: 5) {
                Circle()
                  .fill(swatch(for: style))
                  .frame(width: 7, height: 7)
                Text(style.rawValue)
                  .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
              }
              .foregroundStyle(selected ? Ink.text : Ink.secondary)
              .padding(.horizontal, 8)
              .frame(height: 24)
              .contentShape(Rectangle())
            }
            .buttonStyle(
              SurfaceButton(selected: selected, accent: accent, radius: 7, restingGlass: false)
            )
            .accessibilityAddTraits(selected ? .isSelected : [])
          }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 2)
      }
      .scrollIndicators(.hidden)
    }
  }

  private var slidersSection: some View {
    VStack(alignment: .leading, spacing: 5) {
      sliderRow("Intensity") {
        LiquidSlider(
          title: "Filter intensity",
          value: $workspace.mirrorCustomization.intensity,
          range: 0...1, step: 0.02, increment: 0.1,
          readout: .percentage, accent: accent, height: 21, appliesDuringDrag: true)
      }
      HStack(spacing: 8) {
        sliderRow("Warmth", compact: true) {
          LiquidSlider(
            title: "Color warmth",
            value: $workspace.mirrorCustomization.warmth,
            range: -1...1, step: 0.05, increment: 0.15,
            readout: .percentage, accent: accent, height: 21, appliesDuringDrag: true)
        }
        sliderRow("Glow", compact: true) {
          LiquidSlider(
            title: "Soft glow and vignette",
            value: $workspace.mirrorCustomization.glow,
            range: 0...1, step: 0.02, increment: 0.1,
            readout: .percentage, accent: accent, height: 21, appliesDuringDrag: true)
        }
      }
    }
  }

  private func sliderRow<Content: View>(
    _ label: String, compact: Bool = false, @ViewBuilder slider: () -> Content
  ) -> some View {
    HStack(spacing: 6) {
      Text(label)
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(Ink.secondary)
        .frame(width: compact ? 40 : 48, alignment: .leading)
      slider()
    }
  }

  private func sectionTitle(_ title: String, detail: String) -> some View {
    HStack(spacing: 5) {
      Text(title)
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(Ink.text)
      Text(detail)
        .font(.system(size: 9.5))
        .foregroundStyle(Ink.secondary)
    }
  }

  private func swatch(for style: MirrorAestheticStyle) -> Color {
    switch style {
    case .natural: Ink.secondary
    case .studioSoft: Color(red: 0.96, green: 0.92, blue: 0.86)
    case .goldenHour: Color(red: 0.98, green: 0.75, blue: 0.36)
    case .fujiFilm: Color(red: 0.44, green: 0.82, blue: 0.65)
    case .dreamyBloom: Color(red: 0.95, green: 0.72, blue: 0.85)
    case .filmNoir: Color(white: 0.65)
    case .nordicCool: Color(red: 0.62, green: 0.80, blue: 0.96)
    case .cyberNeon: Color(red: 0.34, green: 0.92, blue: 0.96)
    }
  }
}
