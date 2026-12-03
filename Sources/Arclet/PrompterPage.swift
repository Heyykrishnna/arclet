import SwiftUI

struct PrompterPage: View {
  @Bindable var workspace: Workspace
  let accent: Color
  @ViewState private var editing = false
  @ViewState private var running = false
  @ViewState private var wordIndex = 0
  @Namespace private var wordHighlight
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

  private var speech: SpeechController { workspace.speech }
  private var motionEnabled: Bool { !reducedMotion && !systemReduceMotion }

  private var fontSize: CGFloat {
    switch workspace.prompterFontStep {
    case 1: 14
    case 2: 16.5
    default: 19
    }
  }

  private var maxLineCharacters: Int {
    switch workspace.prompterFontStep {
    case 1: 58
    case 2: 48
    default: 39
    }
  }

  private var tokens: [PrompterToken] { PrompterWordTracker.tokens(for: workspace.script) }
  private var lines: [PrompterLine] {
    PrompterWordTracker.lines(from: tokens, maxCharacters: maxLineCharacters)
  }
  private var activeLineID: Int {
    PrompterWordTracker.lineID(forWord: wordIndex, in: lines) ?? 0
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      topBar
      if editing {
        editorBody
      } else {
        stage
        bottomBar
        if let message = speech.message, workspace.prompterMode == .voice {
          Text(message).font(.system(size: 9)).foregroundStyle(Ink.secondary).lineLimit(1)
        }
      }
    }
    .task(id: running) {
      guard running else { return }
      while !Task.isCancelled && wordIndex < tokens.count {
        let current = tokens[wordIndex].text
        let punctuationFactor: Double =
          current.hasSuffix(".") || current.hasSuffix("!") || current.hasSuffix("?")
          ? 1.55 : current.hasSuffix(",") ? 1.25 : 1.0
        let delay = max(0.14, (60.0 / workspace.speed) * punctuationFactor)
        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        guard running else { return }
        if wordIndex + 1 < tokens.count {
          setWordIndex(wordIndex + 1)
        } else {
          running = false
          return
        }
      }
    }
    .onChange(of: speech.transcript) {
      guard workspace.prompterMode == .voice,
        let next = PrompterWordTracker.advanceWordIndex(
          transcript: speech.transcript, tokens: tokens, from: wordIndex)
      else { return }
      setWordIndex(next)
    }
    .onChange(of: workspace.selectedScriptID) {
      running = false
      speech.stop()
      wordIndex = 0
    }
  }

  private var topBar: some View {
    HStack(spacing: 6) {
      GlassMenu(
        title: "Script",
        value: workspace.currentPrompterScript.title,
        icon: "doc.text",
        choices: scriptMenuChoices
      )
      Spacer(minLength: 4)
      modeSwitcher
      GlyphButton(
        icon: editing ? "checkmark" : "square.and.pencil",
        title: editing ? "Done editing" : "Edit script",
        color: editing ? accent : Ink.secondary,
        size: 24
      ) {
        running = false
        speech.stop()
        editing.toggle()
      }
      Button {
        workspace.pinned.toggle()
        feedback(.selection)
      } label: {
        Image(systemName: workspace.pinned ? "lock.fill" : "lock")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(workspace.pinned ? .white : Ink.secondary)
          .frame(width: 24, height: 24)
          .background(
            workspace.pinned ? Color(red: 0.25, green: 0.45, blue: 0.92) : Ink.field,
            in: Circle()
          )
          .overlay {
            Circle().strokeBorder(
              workspace.pinned ? Color.white.opacity(0.28) : Ink.line)
          }
      }
      .buttonStyle(SurfaceButton(restingGlass: false))
      .accessibilityLabel(workspace.pinned ? "Unlock panel" : "Lock panel open")
      .help(workspace.pinned ? "Unlock panel" : "Keep panel open while reading")
    }
  }

  private var scriptMenuChoices: [GlassChoice] {
    var choices = workspace.prompterScripts.map { item in
      GlassChoice(
        title: item.title,
        key: "script-\(item.id.uuidString)",
        icon: "doc.text",
        selected: item.id == workspace.currentPrompterScript.id
      ) {
        workspace.selectPrompterScript(item.id)
      }
    }
    choices.append(
      GlassChoice(title: "New script", icon: "plus") {
        running = false
        speech.stop()
        workspace.addPrompterScript(
          title: "Script \(workspace.prompterScripts.count + 1)", body: "")
        editing = true
      })
    choices.append(
      GlassChoice(title: "Duplicate script", icon: "doc.on.doc") {
        let current = workspace.currentPrompterScript
        workspace.addPrompterScript(title: "\(current.title) Copy", body: current.body)
      })
    choices.append(
      GlassChoice(
        title: "Delete script",
        icon: "trash",
        disabled: workspace.prompterScripts.count <= 1,
        destructive: true
      ) {
        workspace.deleteCurrentPrompterScript()
      })
    return choices
  }

  private var modeSwitcher: some View {
    HStack(spacing: 2) {
      ForEach(PrompterMode.allCases) { mode in
        let selected = workspace.prompterMode == mode
        Button {
          guard workspace.prompterMode != mode else { return }
          running = false
          speech.stop()
          workspace.prompterMode = mode
          feedback(.selection)
        } label: {
          HStack(spacing: 4) {
            Image(systemName: mode.icon).font(.system(size: 10, weight: .semibold))
            Text(mode.rawValue).font(.system(size: 10.5, weight: .semibold))
          }
          .foregroundStyle(selected ? Color(white: 0.08) : Ink.secondary)
          .padding(.horizontal, 9)
          .frame(height: 22)
          .background {
            if selected {
              Capsule()
                .fill(Color.white.opacity(0.92))
                .matchedGeometryEffect(id: "prompterModePill", in: wordHighlight)
            }
          }
          .contentShape(Capsule())
        }
        .buttonStyle(SurfaceButton(restingGlass: false))
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
    .padding(2)
    .background(Ink.field, in: Capsule())
    .overlay { Capsule().strokeBorder(Ink.line) }
    .animation(motionEnabled ? .spring(NotchMotion.pill) : nil, value: workspace.prompterMode)
  }

  private var editorBody: some View {
    VStack(spacing: 6) {
      GlassField(
        title: "Script title",
        icon: "doc.text",
        text: Binding(
          get: { workspace.currentPrompterScript.title },
          set: { workspace.renameCurrentPrompterScript($0) }),
        submit: { editing = false }
      )
      EditorBox(
        text: $workspace.script, placeholder: "Paste or type your script…",
        label: "Teleprompter script"
      )
      .onChange(of: workspace.script) { wordIndex = 0 }
    }
  }

  private var stage: some View {
    ZStack(alignment: .leading) {
      RoundedRectangle(cornerRadius: 11, style: .continuous)
        .fill(Color.black.opacity(0.42))
        .overlay {
          RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Ink.line)
        }
      if tokens.isEmpty {
        EmptyPane(
          icon: "text.alignleft", title: "No script yet",
          detail: "Tap the edit button to write or paste your script.")
      } else {
        Image(systemName: "arrowtriangle.right.fill")
          .font(.system(size: 6.5))
          .foregroundStyle(Ink.secondary.opacity(0.65))
          .padding(.leading, 6)
          .allowsHitTesting(false)
        ScrollViewReader { reader in
          ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: fontSize * 0.44) {
              ForEach(lines) { line in
                HStack(spacing: fontSize * 0.28) {
                  ForEach(line.tokens) { token in
                    wordButton(token)
                  }
                  Spacer(minLength: 0)
                }
                .id(line.id)
              }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 34)
          }
          .scrollIndicators(.hidden)
          .mask {
            LinearGradient(
              stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.20),
                .init(color: .black, location: 0.80),
                .init(color: .clear, location: 1),
              ],
              startPoint: .top, endPoint: .bottom
            )
          }
          .onAppear { reader.scrollTo(activeLineID, anchor: .center) }
          .onChange(of: activeLineID) {
            withAnimation(motionEnabled ? .spring(NotchMotion.control) : nil) {
              reader.scrollTo(activeLineID, anchor: .center)
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .clipped()
  }

  private func wordButton(_ token: PrompterToken) -> some View {
    let isCurrent = token.id == wordIndex
    let isPast = token.id < wordIndex
    return Button {
      setWordIndex(token.id)
      feedback(.selection)
    } label: {
      Text(token.text)
        .font(.system(size: fontSize, weight: isCurrent || !isPast ? .semibold : .medium))
        .foregroundStyle(
          isCurrent ? .white : isPast ? Ink.secondary.opacity(0.42) : Ink.text.opacity(0.92)
        )
        .padding(.horizontal, isCurrent ? 5 : 1)
        .padding(.vertical, 1.5)
        .background {
          if isCurrent {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
              .fill(Color.white.opacity(0.18))
              .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                  .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7)
              }
              .matchedGeometryEffect(id: "activeWordPill", in: wordHighlight)
          }
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(SurfaceButton(restingGlass: false))
  }

  private var bottomBar: some View {
    HStack(spacing: 7) {
      GlyphButton(icon: "backward.end.fill", title: "Restart script", size: 25) {
        running = false
        setWordIndex(0)
        speech.transcript = ""
      }
      .disabled(tokens.isEmpty)

      primaryActionButton

      if workspace.prompterMode == .voice {
        VoiceLevelStrip(
          level: speech.audioLevel, active: speech.listening, motionEnabled: motionEnabled)
        let preview = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        Text(
          preview.isEmpty
            ? (speech.listening ? "Listening…" : "Tap Start Voice")
            : String(preview.suffix(36))
        )
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(Ink.secondary)
        .lineLimit(1)
        .truncationMode(.head)
      } else {
        GlassMenu(
          title: "Reading speed", value: "\(Int(workspace.speed)) wpm",
          choices: [80.0, 100, 125, 150, 180, 220].map { speed in
            GlassChoice(title: "\(Int(speed)) wpm", selected: speed == workspace.speed) {
              workspace.speed = speed
            }
          }
        )
        Text("\(min(tokens.count, wordIndex + 1))/\(max(1, tokens.count))")
          .font(.system(size: 10, design: .monospaced))
          .foregroundStyle(Ink.secondary)
      }

      Spacer(minLength: 2)

      fontStepper
    }
  }

  @ViewBuilder private var primaryActionButton: some View {
    if workspace.prompterMode == .voice {
      let active = speech.listening
      Button {
        if active {
          speech.stop()
        } else {
          running = false
          workspace.pinned = true
          speech.start(context: PrompterText.lines(workspace.script))
        }
        feedback(.control)
      } label: {
        HStack(spacing: 5) {
          Image(systemName: active ? "mic.fill" : "mic")
            .font(.system(size: 10.5, weight: .semibold))
          Text(active ? "Listening" : speech.loading ? "Starting…" : "Start Voice")
            .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(active ? Color(white: 0.08) : Ink.text)
        .padding(.horizontal, 11)
        .frame(height: 26)
        .background(
          active ? Color(red: 0.96, green: 0.80, blue: 0.30) : Color.white.opacity(0.11),
          in: Capsule()
        )
        .overlay {
          Capsule().strokeBorder(active ? Color.white.opacity(0.35) : Ink.line)
        }
      }
      .buttonStyle(SurfaceButton(restingGlass: false))
      .disabled(speech.loading || tokens.isEmpty)
    } else {
      Button {
        speech.stop()
        workspace.pinned = true
        running.toggle()
        feedback(.control)
      } label: {
        HStack(spacing: 5) {
          Image(systemName: running ? "pause.fill" : "play.fill")
            .font(.system(size: 10, weight: .semibold))
          Text(running ? "Pause" : "Auto-scroll").font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(running ? Color(white: 0.08) : Ink.text)
        .padding(.horizontal, 11)
        .frame(height: 26)
        .background(running ? accent : Color.white.opacity(0.11), in: Capsule())
        .overlay { Capsule().strokeBorder(running ? accent.opacity(0.5) : Ink.line) }
      }
      .buttonStyle(SurfaceButton(restingGlass: false))
      .disabled(tokens.isEmpty)
    }
  }

  private var fontStepper: some View {
    HStack(spacing: 4) {
      Button {
        workspace.prompterFontStep = max(1, workspace.prompterFontStep - 1)
        feedback(.selection)
      } label: {
        Image(systemName: "minus").font(.system(size: 9, weight: .bold))
          .frame(width: 18, height: 22).contentShape(Rectangle())
      }
      .buttonStyle(SurfaceButton(restingGlass: false))
      .disabled(workspace.prompterFontStep <= 1)
      .accessibilityLabel("Decrease text size")

      Text("AA \(workspace.prompterFontStep)/3")
        .font(.system(size: 10, weight: .semibold, design: .monospaced))
        .foregroundStyle(Ink.text.opacity(0.88))

      Button {
        workspace.prompterFontStep = min(3, workspace.prompterFontStep + 1)
        feedback(.selection)
      } label: {
        Image(systemName: "plus").font(.system(size: 9, weight: .bold))
          .frame(width: 18, height: 22).contentShape(Rectangle())
      }
      .buttonStyle(SurfaceButton(restingGlass: false))
      .disabled(workspace.prompterFontStep >= 3)
      .accessibilityLabel("Increase text size")
    }
    .padding(.horizontal, 7)
    .frame(height: 26)
    .background(Ink.field, in: Capsule())
    .overlay { Capsule().strokeBorder(Ink.line) }
  }

  private func setWordIndex(_ next: Int) {
    guard !tokens.isEmpty else {
      wordIndex = 0
      return
    }
    let clamped = max(0, min(tokens.count - 1, next))
    if motionEnabled {
      withAnimation(.spring(NotchMotion.micro)) { wordIndex = clamped }
    } else {
      wordIndex = clamped
    }
  }
}

private struct VoiceLevelStrip: View {
  let level: Double
  let active: Bool
  let motionEnabled: Bool

  private let profile: [Double] = [0.35, 0.65, 0.90, 0.55, 1.0, 0.72, 0.86, 0.48, 0.78, 0.40]

  var body: some View {
    HStack(spacing: 2) {
      ForEach(Array(profile.enumerated()), id: \.offset) { _, weight in
        let height = active ? 2.5 + 10.5 * min(1, level * weight + 0.08) : 2.5
        Capsule()
          .fill(
            active
              ? Color(red: 0.96, green: 0.80, blue: 0.30).opacity(0.85)
              : Ink.secondary.opacity(0.35)
          )
          .frame(width: 2, height: height)
      }
    }
    .frame(height: 15)
    .animation(motionEnabled ? .easeOut(duration: 0.09) : nil, value: level)
    .accessibilityHidden(true)
  }
}
