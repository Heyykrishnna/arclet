import SwiftUI

struct AppearanceSettings: View {
  @Bindable var workspace: Workspace
  let accent: Color
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.colorScheme) private var scheme

  private var background: BackdropPreferences { workspace.background }

  var body: some View {
    Group {
      SettingsGroup("Background", icon: "photo") { backgroundSettings }
      SettingsGroup("Color and finish", icon: "paintpalette") {
        SettingsRow("Accent") {
          HStack(spacing: 5) {
            ForEach(Accent.allCases) { choice in
              let color = choice.color(for: scheme)
              Button {
                guard workspace.accent != choice || workspace.customAccent != nil else { return }
                workspace.customAccent = nil
                workspace.accent = choice
                feedback(.selection)
              } label: {
                Circle().fill(color).frame(width: 12, height: 12)
                  .padding(4)
                  .overlay {
                    Circle().strokeBorder(
                      choice == workspace.accent && workspace.customAccent == nil ? color : .clear)
                  }
              }
              .buttonStyle(SurfaceButton(restingGlass: false))
              .accessibilityLabel(choice.rawValue)
              .accessibilityAddTraits(
                choice == workspace.accent && workspace.customAccent == nil ? .isSelected : [])
            }
          }
        }
        SettingsRow("Custom accent") {
          if let custom = workspace.customAccent {
            Circle().fill(custom.color).frame(width: 12, height: 12)
              .overlay { Circle().strokeBorder(Ink.line) }
              .accessibilityHidden(true)
          }
          HexColorField(
            title: "Custom accent hex color", color: workspace.customAccent,
            set: { workspace.customAccent = $0 }, report: workspace.announce
          )
          .frame(width: 148)
        }
        SettingsRow("Glass finish") {
          GlassSegments(
            title: "Glass finish", choices: Surface.allCases, selection: $workspace.surface
          ) { $0.rawValue }
          .frame(width: 148)
        }
      }
    }
  }

  @ViewBuilder private var backgroundSettings: some View {
    SettingsRow("Background") {
      GlassMenu(
        title: "Background", value: background.style.rawValue, width: 148,
        choices: BackdropStyle.allCases.map { style in
          GlassChoice(title: style.rawValue, selected: style == background.style) {
            if style == .photo, background.photo == nil {
              background.choosePhoto(report: workspace.announce)
            } else {
              background.style = style
            }
          }
        }
      )
      .disabled(background.importing)
    }
    if background.style == .color {
      SettingsRow("Hex color") {
        Circle().fill(background.color.color).frame(width: 12, height: 12)
          .overlay { Circle().strokeBorder(Ink.line) }
          .accessibilityHidden(true)
        HexColorField(
          title: "Background hex color", color: background.color,
          set: { background.color = $0 }, report: workspace.announce
        )
        .frame(width: 148)
      }
    }
    if background.importing {
      SettingsRow("Choosing background photo") {
        ProgressView().controlSize(.small)
      }
    } else if background.style == .photo {
      SettingsRow("Background photo") {
        ActionButton(title: "Change photo", icon: "photo") {
          background.choosePhoto(report: workspace.announce)
        }
      }
    }
  }
}

private struct HexColorField: View {
  let title: String
  let color: BackdropRGB?
  let set: (BackdropRGB) -> Void
  let report: (String) -> Void
  @ViewState private var hex = ""

  var body: some View {
    HStack(spacing: 3) {
      GlassField(title: title, icon: "paintbrush.pointed", text: $hex, submit: apply)
      GlyphButton(icon: "checkmark", title: "Apply \(title.lowercased())", size: 21, action: apply)
        .disabled(hex.isEmpty)
    }
    .onChange(of: color, initial: true) { hex = color?.hex ?? "" }
  }

  private func apply() {
    guard let color = BackdropRGB(hex: hex) else {
      report("Enter a six-digit hex color, such as #47BBD3.")
      return
    }
    set(color)
    hex = color.hex
  }
}
