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
