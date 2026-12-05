import SwiftUI

struct ToolsPage: View {
  @Bindable var workspace: Workspace
  let accent: Color
  @ViewState private var shortcut = ""
  @ViewState private var clipboardQuery = ""
  @ViewState private var selectedColorID: UUID?
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  private var motionEnabled: Bool { !reducedMotion && !systemReducedMotion }

  var body: some View {
    HStack(spacing: 9) {
      Card(padding: 2) {
        ScrollView {
          VStack(spacing: 3) {
            ForEach(ToolPage.allCases) { tool in
              let active = workspace.tool == tool
              Button {
                if workspace.tool != tool { feedback(.selection) }
                workspace.select(.tools, tool: tool)
              } label: {
                Label(tool.rawValue, systemImage: tool.icon)
                  .font(.system(size: 11, weight: active ? .semibold : .medium))
                  .lineLimit(1)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .frame(height: 26).padding(.horizontal, 7)
                  .foregroundStyle(active ? accent : Ink.secondary)
                  .contentShape(Rectangle())
              }
              .buttonStyle(SurfaceButton(selected: active, accent: accent, restingGlass: false))
              .accessibilityAddTraits(active ? .isSelected : [])
            }
          }
          .padding(5)
        }
        .scrollIndicators(.hidden)
      }.frame(width: 116)
      Card(tint: workspace.tool == .prompter ? accent : .clear) {
        ZStack(alignment: .topLeading) {
          content
            .id(workspace.tool)
            .transition(
              motionEnabled
                ? .scale(scale: 0.972).combined(with: .opacity)
                : .opacity
            )
        }
        .animation(motionEnabled ? .spring(NotchMotion.page) : nil, value: workspace.tool)
      }
    }
  }

  @ViewBuilder private var content: some View {
    switch workspace.tool {
    case .notes: notes
    case .prompter: PrompterPage(workspace: workspace, accent: accent)
    case .mirror: mirror
    case .clipboard: clipboard
    case .colors: colors
    case .shortcuts: shortcuts
    case .controls: SystemControlsPage(workspace: workspace, accent: accent)
    }
  }

  private var notes: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Spacer()
        GlyphButton(icon: "doc.on.doc", title: "Copy note", size: 23) {
          workspace.copy(workspace.notes)
        }
        .disabled(workspace.notes.isEmpty)
      }
      EditorBox(text: $workspace.notes, placeholder: "Write a quick note…", label: "Quick note")
    }
  }

  private var mirror: some View {
    let camera = workspace.mirror
    return VStack(alignment: .leading, spacing: 7) {
      if camera.running {
        ActionButton(title: "Stop camera", icon: "stop.fill") { camera.stop() }
          .frame(maxWidth: .infinity, alignment: .trailing)
      }
      if camera.running {
        CameraPreview(session: camera.session)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .clipped().clipShape(RoundedRectangle(cornerRadius: 8))
          .accessibilityLabel("Mirrored camera preview")
      } else if camera.loading {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).controlSize(.small)
      } else {
        EmptyPane(
          icon: "video", title: "Check your camera",
          detail: camera.message ?? "A mirrored preview for a quick check before calls.")
        ActionButton(title: "Start camera", icon: "video", tint: accent) {
          workspace.pinned = true
          camera.start()
        }.frame(maxWidth: .infinity)
      }
    }
  }

  private var clipboard: some View {
    let trimmedQuery = clipboardQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    let visibleItems =
      trimmedQuery.isEmpty
      ? workspace.clipboard
      : workspace.clipboard.filter { $0.text.localizedCaseInsensitiveContains(trimmedQuery) }
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        if !workspace.clipboard.isEmpty {
          GlassField(
            title: "Filter clips", icon: "magnifyingglass", text: $clipboardQuery, submit: {}
          )
        }
        Spacer(minLength: 2)
        if workspace.clipboard.contains(where: { !$0.pinned }) {
          ActionButton(title: "Clear") { workspace.clearUnpinnedClipboard() }
        }
        Text("Keep history").font(.system(size: 10)).foregroundStyle(Ink.secondary)
        GlassToggle(title: "Keep clipboard history", isOn: $workspace.trackClipboard)
      }
      if !workspace.trackClipboard {
        EmptyPane(
          icon: "list.clipboard", title: "Clipboard history is off",
          detail: "Turn it on to keep up to 25 copied text items with pinning and color swatches.")
      } else if workspace.clipboard.isEmpty {
        EmptyPane(
          icon: "doc.on.clipboard", title: "No copied text yet",
          detail: "Copy text, links, or hex colors in any app and they will appear here.")
      } else if visibleItems.isEmpty {
        EmptyPane(
          icon: "magnifyingglass", title: "No matching clips",
          detail: "Try another search filter.")
      } else {
        ScrollView {
          VStack(spacing: 4) {
            ForEach(visibleItems) { item in
              HStack(spacing: 5) {
                Button {
                  workspace.copy(item.text)
                  feedback(.success)
                } label: {
                  HStack(spacing: 6) {
                    if let color = item.hexColor {
                      Circle().fill(color.color).frame(width: 11, height: 11)
                        .overlay { Circle().strokeBorder(Ink.line) }
                    }
                    Text(item.text).font(.system(size: 11)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.date, format: .dateTime.hour().minute())
                      .font(.system(size: 9, design: .monospaced)).foregroundStyle(Ink.secondary)
                    Image(systemName: "doc.on.doc").font(.system(size: 10)).foregroundStyle(accent)
                  }.padding(6).contentShape(Rectangle())
                }.buttonStyle(SurfaceButton(restingGlass: false))
                  .accessibilityHint("Copy this item")
                if let url = item.linkURL {
                  GlyphButton(icon: "arrow.up.right", title: "Open link", size: 22) {
                    NSWorkspace.shared.open(url)
                  }
                }
                GlyphButton(
                  icon: item.pinned ? "pin.fill" : "pin",
                  title: item.pinned ? "Unpin clip" : "Pin clip",
                  color: item.pinned ? accent : Ink.secondary,
                  size: 22
                ) {
                  workspace.togglePinClipboard(item.id)
                }
              }
            }
          }
          .padding(.horizontal, 4)
          .padding(.vertical, 3)
        }
      }
    }
  }

  private var colors: some View {
    let active =
      workspace.pickedColors.first { $0.id == selectedColorID } ?? workspace.pickedColors.first
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        ActionButton(title: "Sample screen color", icon: "eyedropper", tint: accent) {
          workspace.sampleScreenColor()
        }
        Spacer()
        if let active {
          ActionButton(title: "Use as backdrop", icon: "paintbrush") {
            workspace.background.color = BackdropRGB(
              red: active.red, green: active.green, blue: active.blue)
            workspace.background.style = .color
          }
        }
      }
      if let active {
        HStack(spacing: 12) {
          RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(Color(red: active.red, green: active.green, blue: active.blue))
            .frame(width: 72, height: 72)
            .overlay {
              RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Ink.line)
            }
          VStack(alignment: .leading, spacing: 5) {
            colorCopyRow("HEX", value: active.hex)
            colorCopyRow("RGB", value: active.rgbString)
            colorCopyRow("HSL", value: active.hslString)
            colorCopyRow("SwiftUI", value: active.swiftUILiteral)
          }
        }
        if workspace.pickedColors.count > 1 {
          ScrollView(.horizontal) {
            HStack(spacing: 6) {
              ForEach(workspace.pickedColors) { item in
                let selected = item.id == active.id
                Button {
                  selectedColorID = item.id
                  workspace.copy(item.hex)
                  feedback(.success)
                } label: {
                  Circle()
                    .fill(Color(red: item.red, green: item.green, blue: item.blue))
                    .frame(width: 18, height: 18)
                    .padding(2)
                    .overlay {
                      Circle().strokeBorder(
                        selected ? accent : Ink.line, lineWidth: selected ? 1.5 : 1)
                    }
                }
                .buttonStyle(SurfaceButton(restingGlass: false))
                .accessibilityLabel(item.hex)
                .help("Copy \(item.hex)")
              }
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 3)
          }
          .scrollIndicators(.hidden)
        }
        Spacer(minLength: 0)
      } else {
        EmptyPane(
          icon: "eyedropper", title: "Color eyedropper",
          detail: "Pick any color on screen to copy HEX, RGB, HSL, or SwiftUI values.")
      }
    }
  }

  private func colorCopyRow(_ label: String, value: String) -> some View {
    Button {
      workspace.copy(value)
      feedback(.success)
    } label: {
      HStack(spacing: 6) {
        Text(label).font(.system(size: 9, weight: .semibold)).foregroundStyle(Ink.secondary)
          .frame(width: 42, alignment: .leading)
        Text(value).font(.system(size: 10, design: .monospaced)).foregroundStyle(Ink.text)
          .lineLimit(1)
        Spacer(minLength: 4)
        Image(systemName: "doc.on.doc").font(.system(size: 9)).foregroundStyle(accent)
      }
      .padding(.horizontal, 6).padding(.vertical, 3)
      .background(Ink.field, in: RoundedRectangle(cornerRadius: 6))
    }
    .buttonStyle(SurfaceButton(restingGlass: false))
  }

  private var shortcuts: some View {
    VStack(alignment: .leading, spacing: 7) {
      if workspace.shortcuts.isEmpty {
        EmptyPane(
          icon: "command", title: "Run a shortcut from the notch",
          detail: "Enter the exact name of a shortcut from the Shortcuts app.")
      } else {
        ScrollView {
          VStack(spacing: 3) {
            ForEach(workspace.shortcuts, id: \.self) { name in
              HStack {
                Button {
                  workspace.runShortcut(name)
                  feedback(.control)
                } label: {
                  Label(name, systemImage: "play.circle")
                    .font(.system(size: 12)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                }.buttonStyle(SurfaceButton(restingGlass: false))
                GlyphButton(icon: "xmark", title: "Remove \(name)", size: 22) {
                  workspace.shortcuts.removeAll { $0 == name }
                }
              }
            }
          }
          .padding(.horizontal, 4)
          .padding(.vertical, 3)
        }
      }
      HStack(spacing: 6) {
        GlassField(title: "Shortcut name", icon: "command", text: $shortcut, submit: addShortcut)
        GlyphButton(
          icon: "plus", title: "Add shortcut", color: accent, size: 23, action: addShortcut
        )
        .disabled(shortcut.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
  }

  private func addShortcut() {
    workspace.addShortcut(shortcut)
    shortcut = ""
    feedback(.success)
  }
}

struct EditorBox: View {
  @Binding var text: String
  let placeholder: String
  let label: String
  @Environment(\.notchSnapshot) private var snapshot
  @Environment(\.notchRequestKeyboard) private var requestKeyboard
  @FocusState private var focused: Bool

  var body: some View {
    ZStack(alignment: .topLeading) {
      if snapshot {
        Text(text).font(.system(size: 13)).foregroundStyle(Ink.text)
          .padding(.leading, 11).padding(.top, 8)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .clipped()
      } else {
        TextEditor(text: $text)
          .font(.system(size: 13)).scrollContentBackground(.hidden)
          .padding(6).accessibilityLabel(label)
          .focused($focused)
          .onChange(of: focused) { if focused { requestKeyboard() } }
      }
      if text.isEmpty {
        Text(placeholder).font(.system(size: 13)).foregroundStyle(Ink.secondary)
          .padding(.leading, 11).padding(.top, 8)
          .allowsHitTesting(false).accessibilityHidden(true)
      }
    }
    .background(Ink.field, in: RoundedRectangle(cornerRadius: 8))
    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.line).allowsHitTesting(false) }
  }
}
