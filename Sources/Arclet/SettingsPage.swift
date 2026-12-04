import SwiftUI

struct SettingsPage: View {
  @Bindable var workspace: Workspace
  let accent: Color
  let layout: PanelLayout
  @ViewState private var section: SettingsSection = .appearance
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.colorScheme) private var scheme

  private var background: BackdropPreferences { workspace.background }
  private var transition: Animation? {
    workspace.reduceMotion || systemReducedMotion
      ? nil : .spring(NotchMotion.page)
  }

  var body: some View {
    HStack(spacing: 9) {
      Card(padding: 7) {
        ScrollView {
          VStack(spacing: 3) {
            ForEach(SettingsSection.allCases) { item in
              Button {
                guard section != item else { return }
                section = item
                feedback(.selection)
              } label: {
                Label(item.rawValue, systemImage: item.icon)
                  .font(.system(size: 12, weight: .medium))
                  .foregroundStyle(section == item ? accent : Ink.secondary)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .frame(height: 30)
                  .padding(.horizontal, 8)
                  .contentShape(Rectangle())
              }
              .buttonStyle(
                SurfaceButton(selected: section == item, accent: accent, restingGlass: false)
              )
              .accessibilityAddTraits(section == item ? .isSelected : [])
            }
          }
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
      }
      .frame(width: 138)

      Card(tint: accent, padding: 10) {
        ZStack(alignment: .topLeading) {
          ScrollView {
            VStack(alignment: .leading, spacing: 2) { sectionContent }
              .padding(.horizontal, 4)
          }
          .scrollIndicators(.automatic)
          .id(section)
          .transition(
            workspace.reduceMotion || systemReducedMotion
              ? .opacity
              : .move(edge: .bottom).combined(with: .scale(scale: 0.98)).combined(with: .opacity)
          )
        }
        .animation(transition, value: section)
      }
    }
  }

  @ViewBuilder private var sectionContent: some View {
    switch section {
    case .appearance: appearance
    case .layout: PanelLayoutSettings(workspace: workspace, layout: layout, accent: accent)
    case .behavior: behavior
    case .media: media
    case .focus: focus
    }
  }

  private var appearance: some View {
    Group {
      backgroundSettings
      row("Accent") {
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
      row("Custom accent") {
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
      row("Glass finish") {
        GlassSegments(
          title: "Glass finish", choices: Surface.allCases, selection: $workspace.surface
        ) { $0.rawValue }
        .frame(width: 148)
      }
      row("Panel size") {
        GlassSegments(
          title: "Panel size", choices: PanelDensity.allCases, selection: $workspace.density
        ) { $0.label }
        .frame(width: 148)
      }
      row("Display") {
        GlassMenu(
          title: "Display",
          value: workspace.screenChoices.first { $0.id == workspace.displayID }?.name
            ?? "Automatic",
          width: 148,
          choices: [
            GlassChoice(title: "Automatic", selected: workspace.displayID == 0) {
              workspace.displayID = 0
            }
          ]
            + workspace.screenChoices.filter { $0.id != 0 }.map { screen in
              GlassChoice(
                title: screen.name, key: "display-\(screen.id)", icon: "display",
                selected: screen.id == workspace.displayID
              ) { workspace.displayID = screen.id }
            }
        )
      }
      if !hardware {
        row("Horizontal alignment") {
          LiquidSlider(
            title: "Horizontal alignment", value: $workspace.horizontalOffset,
            range: -80...80, step: 1, accent: accent, appliesDuringDrag: true
          )
          .frame(width: 106)
          GlyphButton(
            icon: "scope", title: "Reset horizontal alignment", color: accent, size: 21
          ) { workspace.horizontalOffset = 0 }
        }
      }
    }
  }

  private var behavior: some View {
    Group {
      row("Open with") {
        GlassMenu(
          title: "Open with", value: workspace.trigger.rawValue, width: 148,
          choices: Trigger.allCases.map { trigger in
            GlassChoice(title: trigger.rawValue, selected: trigger == workspace.trigger) {
              workspace.trigger = trigger
            }
          }
        )
      }
      row("Panel motion") {
        GlassSegments(
          title: "Panel motion", choices: MotionProfile.allCases,
          selection: $workspace.motionProfile
        ) { $0.rawValue }
        .frame(width: 236)
        .disabled(workspace.reduceMotion || systemReducedMotion)
      }
      row("Motion friction") {
        GlassSegments(
          title: "Motion friction", choices: MotionFriction.allCases,
          selection: $workspace.motionFriction
        ) { $0.rawValue }
        .frame(width: 196)
        .disabled(workspace.reduceMotion || systemReducedMotion)
      }
      toggle("Reduce motion", value: $workspace.reduceMotion)
      toggle("Trackpad haptics", value: $workspace.trackpadFeedback)
      toggle("Remember last section", value: $workspace.rememberSection)
      toggle(
        "Launch at login",
        value: Binding(
          get: {
            workspace.loginStatus == .enabled || workspace.loginStatus == .requiresApproval
          },
          set: workspace.toggleLogin
        ))
      row("Keyboard shortcut") {
        Text(workspace.keyboardAvailable ? "⇧⌥Space" : "Unavailable")
          .font(.system(size: 11, weight: .medium))
          .foregroundStyle(Ink.secondary)
          .accessibilityLabel(
            workspace.keyboardAvailable ? "Shift Option Space" : "Unavailable")
      }
    }
  }

  private var media: some View {
    Group {
      toggle("Compact activity", value: $workspace.showLive)
      toggle("Calendar event countdown", value: $workspace.showEventCountdown)
        .disabled(!workspace.showLive)
        .help("Shows a 60-second countdown in the notch before an upcoming calendar event.")
      toggle(
        "Detect browser media",
        value: Binding(
          get: { workspace.media.autoDetectBrowsers },
          set: { workspace.media.autoDetectBrowsers = $0 }
        )
      )
      .help("Detects active playback and site favicons from Chrome, Safari, Arc, Brave, and Edge.")
      if #available(macOS 14.2, *) {
        toggle("Audio-reactive waveform", value: $workspace.reactiveWave)
          .disabled(!workspace.showLive)
          .help("Uses playback levels from your selected player with macOS permission.")
      }
      toggle(
        "Find lyrics automatically",
        value: Binding(
          get: { workspace.media.lyricController.automatic },
          set: workspace.media.lyricController.setAutomatic
        )
      )
      .help("Looks up the playing track’s title, artist, album, and duration on LRCLIB.")
    }
  }

  private var focus: some View {
    Group {
      ForEach(TimerMode.allCases) { mode in
        timerDuration(mode)
      }
      Rectangle().fill(Ink.line).frame(height: 1).padding(.vertical, 4)
      toggle("Start short break automatically", value: $workspace.automaticallyStartBreak)
        .help("Starts the configured short break when a focus session ends.")
    }
  }

  @ViewBuilder private var backgroundSettings: some View {
    row("Background") {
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
      row("Hex color") {
        Circle().fill(background.color.color).frame(width: 12, height: 12)
          .overlay { Circle().strokeBorder(Ink.line) }
          .accessibilityHidden(true)
        BackgroundColorField(background: background, report: workspace.announce)
          .frame(width: 120)
      }
    }
    if background.importing {
      row("Choosing background photo") {
        ProgressView().controlSize(.small)
      }
    } else if background.style == .photo {
      row("Background photo") {
        ActionButton(title: "Change photo", icon: "photo") {
          background.choosePhoto(report: workspace.announce)
        }
      }
    }
  }

  private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View
  {
    HStack(spacing: 5) {
      Text(label).font(.system(size: 12)).lineLimit(1)
      Spacer(minLength: 2)
      content()
    }.frame(minHeight: 28)
  }

  private func toggle(_ label: String, value: Binding<Bool>) -> some View {
    row(label) { GlassToggle(title: label, isOn: value) }
  }

  private func timerDuration(_ mode: TimerMode) -> some View {
    let minutes = workspace.minutes(for: mode)
    return row(mode.rawValue) {
      GlyphButton(icon: "minus", title: "Decrease \(mode.rawValue) duration", size: 21) {
        workspace.setMinutes(minutes - 1, mode: mode)
      }.disabled(minutes <= 1)
      Text("\(minutes) min").font(.system(size: 10, weight: .medium)).monospacedDigit()
        .frame(minWidth: 39)
      GlyphButton(icon: "plus", title: "Increase \(mode.rawValue) duration", size: 21) {
        workspace.setMinutes(minutes + 1, mode: mode)
      }.disabled(minutes >= 180)
    }
  }
}

private enum SettingsSection: String, CaseIterable, Identifiable {
  case appearance = "Appearance"
  case behavior = "Behavior"
  case media = "Media"
  case focus = "Focus"

  var id: Self { self }

  var icon: String {
    switch self {
    case .appearance: "paintpalette"
    case .behavior: "slider.horizontal.3"
    case .media: "waveform"
    case .focus: "timer"
    }
  }
}

private struct BackgroundColorField: View {
  let background: BackdropPreferences
  let report: (String) -> Void
  @ViewState private var hex = ""

  var body: some View {
    HStack(spacing: 3) {
      GlassField(
        title: "Background hex color", icon: "paintbrush.pointed", text: $hex, submit: apply)
      GlyphButton(icon: "checkmark", title: "Apply background color", size: 21, action: apply)
    }
    .onChange(of: background.color, initial: true) { hex = background.color.hex }
  }

  private func apply() {
    guard let color = BackdropRGB(hex: hex) else {
      report("Enter a six-digit hex color, such as #203540.")
      return
    }
    background.color = color
    hex = color.hex
  }
}
