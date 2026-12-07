import AppKit
import SwiftUI

struct SettingsPage: View {
  @Bindable var workspace: Workspace
  let layout: PanelLayout
  var openFeature: (WorkspaceTab, ToolPage?) -> Void = { _, _ in }
  var quit: @MainActor @Sendable () -> Void = { NSApp.terminate(nil) }
  @ViewState var section: SettingsSection = .general
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.colorScheme) private var scheme

  private var accent: Color { workspace.accentColor(for: scheme) }
  private var motion: Animation? {
    workspace.reduceMotion || systemReducedMotion ? nil : .easeOut(duration: 0.19)
  }

  var body: some View {
    HStack(spacing: 0) {
      SettingsSidebar(selection: $section, friction: workspace.motionFriction, quit: quitApp)
        .padding(10)
      detail
    }
    .background(Ink.popover)
    .foregroundStyle(Ink.text)
    .tint(section.tint)
    .environment(\.notchReducedMotion, workspace.reduceMotion)
  }

  private var detail: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 11) {
        SettingsIconBadge(tint: section.tint, size: 35) {
          Image(systemName: section.icon)
            .font(.system(size: 17, weight: .semibold))
        }
        Text(section.rawValue)
          .font(.system(size: 25, weight: .semibold))
          .tracking(-0.5)
          .accessibilityAddTraits(.isHeader)
      }
      .padding(.horizontal, 26)
      .padding(.top, 22)
      .padding(.bottom, 18)
      ZStack(alignment: .topLeading) {
        ScrollView {
          VStack(alignment: .leading, spacing: 19) { sectionContent }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, 27)
            .padding(.top, 3)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(section)
        .transition(.opacity)
      }
      .animation(motion, value: section)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .overlay(alignment: .bottom) {
      if let message = workspace.notification {
        Label(message, systemImage: "info.circle")
          .font(.system(size: 12, weight: .medium))
          .padding(.horizontal, 14)
          .padding(.vertical, 9)
          .background(Ink.popover, in: RoundedRectangle(cornerRadius: 10))
          .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.line) }
          .shadow(color: .black.opacity(0.15), radius: 7, y: 3)
          .padding(14)
          .allowsHitTesting(false)
          .accessibilityAddTraits(.updatesFrequently)
      }
    }
  }

  @ViewBuilder private var sectionContent: some View {
    switch section {
    case .general: general
    case .appearance: AppearanceSettings(workspace: workspace, accent: accent)
    case .layout: PanelLayoutSettings(workspace: workspace, layout: layout, accent: accent)
    case .dock: dock
    case .motion: motionSettings
    case .media: MediaSettings(workspace: workspace, openMedia: { openFeature(.media, nil) })
    case .activities: activities
    case .focus: focus
    case .tools: tools
    }
  }

  private var general: some View {
    Group {
      SettingsGroup("Startup", icon: "power") {
        toggle(
          "Launch at login", icon: "power",
          value: Binding(
            get: {
              workspace.loginStatus == .enabled || workspace.loginStatus == .requiresApproval
            },
            set: workspace.toggleLogin
          ))
        toggle(
          "Remember last section", icon: "clock.arrow.circlepath", value: $workspace.rememberSection
        )
      }
      SettingsGroup("Opening Arclet", icon: "rectangle.topthird.inset.filled") {
        row("Open with", icon: "cursorarrow") {
          GlassMenu(
            title: "Open with", value: workspace.trigger.rawValue, width: 148,
            choices: Trigger.allCases.map { trigger in
              GlassChoice(title: trigger.rawValue, selected: trigger == workspace.trigger) {
                workspace.trigger = trigger
              }
            })
        }
        row("Toggle the notch", icon: "keyboard") {
          shortcut(
            workspace.keyboardAvailable ? "⇧⌥Space" : "Unavailable",
            spoken: workspace.keyboardAvailable ? "Shift Option Space" : "Unavailable")
        }
        row("Open Settings", icon: "gearshape") {
          shortcut("⌘,", spoken: "Command Comma")
        }
      }
      SettingsGroup("Application", icon: "app.badge") {
        row("Version", icon: "info.circle") {
          Text(Self.versionSummary)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(Ink.secondary)
        }
        SettingsRow(
          "Quit Arclet", icon: "power",
          detail: "Close the notch overlay and stop background tracking."
        ) {
          HStack(spacing: 8) {
            shortcut("⌘Q", spoken: "Command Q")
            ActionButton(
              title: "Quit Arclet", icon: "power",
              tint: Color(red: 0.96, green: 0.35, blue: 0.34)
            ) {
              quitApp()
            }
          }
        }
      }
    }
  }

  private static var versionSummary: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "1.8.3"
    let build = info?["CFBundleVersion"] as? String ?? "22"
    return "v\(version) (\(build))"
  }

  private func quitApp() {
    feedback(.boundary)
    quit()
  }

  private func shortcut(_ title: String, spoken: String) -> some View {
    Text(title)
      .font(.system(size: 12, weight: .medium, design: .monospaced))
      .foregroundStyle(Ink.secondary)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(Ink.field, in: RoundedRectangle(cornerRadius: 6))
      .accessibilityLabel(spoken)
  }

  private var motionSettings: some View {
    Group {
      SettingsGroup("Animation", icon: "sparkles") {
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
      }
      SettingsGroup("Feedback", icon: "hand.tap") {
        toggle("Trackpad haptics", value: $workspace.trackpadFeedback)
      }
    }
  }

  private var dock: some View {
    Group {
      SettingsGroup("Labels", icon: "textformat") {
        toggle(
          "Show the selected tab’s label", value: $workspace.panelCustomization.showsDockLabels)
      }
      SettingsGroup("Visible sections", icon: "rectangle.3.group") {
        ForEach(WorkspaceTab.allCases.filter { $0 != .home }) { tab in
          toggle(
            tab.rawValue, icon: tab.icon,
            value: Binding(
              get: { !workspace.panelCustomization.hiddenDockTabs.contains(tab) },
              set: { visible in
                if visible {
                  workspace.panelCustomization.hiddenDockTabs.remove(tab)
                } else {
                  workspace.panelCustomization.hiddenDockTabs.insert(tab)
                }
              }
            ))
        }
      }
    }
  }

  private var activities: some View {
    Group {
      SettingsGroup("Compact notch", icon: "capsule") {
        toggle("Show live activities", value: $workspace.showLive)
      }
      SettingsGroup("Activities", icon: "bolt.horizontal.circle") {
        ForEach(CompactItem.allCases) { item in
          toggle(
            item.rawValue, icon: item.icon,
            detail: item == .playback ? "Show album artwork for the current track." : nil,
            value: Binding(
              get: { workspace.panelCustomization.compactItems.contains(item) },
              set: { visible in
                if visible {
                  workspace.panelCustomization.compactItems.insert(item)
                } else {
                  workspace.panelCustomization.compactItems.remove(item)
                }
              }
            )
          )
          .disabled(!workspace.showLive)
        }
        toggle("Calendar event countdown", icon: "calendar", value: $workspace.showEventCountdown)
          .disabled(!workspace.showLive)
          .help("Shows upcoming events in the compact notch.")
      }
      SettingsGroup("System", icon: "control") {
        feature("Sound and brightness", icon: "slider.horizontal.3", tab: .tools, tool: .controls)
        feature("Calendar", icon: "calendar", tab: .calendar)
      }
    }
  }

  private var focus: some View {
    Group {
      SettingsGroup("Timer durations", icon: "timer") {
        ForEach(TimerMode.allCases) { mode in timerDuration(mode) }
      }
      SettingsGroup("Session behavior", icon: "arrow.clockwise") {
        toggle("Start short break automatically", value: $workspace.automaticallyStartBreak)
          .help("Starts the configured short break when a focus session ends.")
        feature("Focus timer and stopwatch", icon: "stopwatch", tab: .focus)
      }
    }
  }

  private var tools: some View {
    Group {
      SettingsGroup("Privacy", icon: "lock.shield") {
        toggle("Keep clipboard history", icon: "list.clipboard", value: $workspace.trackClipboard)
          .help("Keeps recent clipboard items in memory for this Arclet session.")
        feature("Clipboard history", icon: "list.clipboard", tab: .tools, tool: .clipboard)
      }
      SettingsGroup("Open in the notch", icon: "square.grid.2x2") {
        feature("Shelf and conversion", icon: "tray", tab: .shelf)
        feature("Notes, Prompter, and other tools", icon: "sparkle", tab: .tools)
        feature("Coding agent usage", icon: "cpu", tab: .agents)
      }
    }
  }

  private func feature(
    _ title: String, icon: String, tab: WorkspaceTab, tool: ToolPage? = nil
  ) -> some View {
    Button {
      openFeature(tab, tool)
      feedback(.control)
    } label: {
      SettingsRow(title, icon: icon) {
        Image(systemName: "arrow.up.right")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(Ink.secondary)
          .accessibilityHidden(true)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityHint("Opens the notch")
  }

  private func row<Content: View>(
    _ label: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    SettingsRow(label, icon: icon, content: content)
  }

  private func toggle(
    _ label: String, icon: String? = nil, detail: String? = nil, value: Binding<Bool>
  ) -> some View {
    SettingsToggle(title: label, icon: icon, detail: detail, isOn: value)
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

enum SettingsSection: String, CaseIterable, Identifiable {
  case general = "General"
  case appearance = "Appearance"
  case layout = "Notch & Display"
  case dock = "Dock"
  case motion = "Motion"
  case media = "Media"
  case activities = "Live Activities"
  case focus = "Focus"
  case tools = "Tools & Privacy"

  var id: Self { self }

  var icon: String {
    switch self {
    case .general: "gearshape"
    case .appearance: "paintpalette"
    case .layout: "display"
    case .dock: "rectangle.3.group"
    case .motion: "sparkles"
    case .media: "waveform"
    case .activities: "bolt.horizontal.circle"
    case .focus: "timer"
    case .tools: "lock.shield"
    }
  }

  var tint: Color {
    switch self {
    case .general, .layout: .blue
    case .appearance, .motion: .indigo
    case .dock, .tools: .teal
    case .media: .pink
    case .activities: .cyan
    case .focus: .orange
    }
  }
}

extension CompactItem {
  fileprivate var icon: String {
    switch self {
    case .playback: "waveform"
    case .timer: "timer"
    case .stopwatch: "stopwatch"
    case .volume: "speaker.wave.2"
    case .power: "bolt"
    case .bluetooth: "headphones"
    case .brightness: "sun.max"
    }
  }
}
