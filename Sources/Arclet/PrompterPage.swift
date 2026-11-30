import SwiftUI

struct PrompterPage: View {
  @Bindable var workspace: Workspace
  let accent: Color
  @ViewState private var editing = true
  @ViewState private var running = false
  @ViewState private var index = 0
  @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

  private var lines: [String] { PrompterText.lines(workspace.script) }
  private var speech: SpeechController { workspace.speech }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 5) {
        Spacer()
        ActionButton(
          title: editing ? "Read" : "Edit script",
          icon: editing ? "text.justify.leading" : "square.and.pencil"
        ) {
          running = false
          speech.stop()
          editing.toggle()
        }.disabled(editing && lines.isEmpty)
      }
      if editing {
        EditorBox(
          text: $workspace.script, placeholder: "Paste or type your script…",
          label: "Teleprompter script"
        )
        .onChange(of: workspace.script) { index = 0 }
      } else {
        reading
        controls
        if let message = speech.message {
          Text(message).font(.system(size: 9)).foregroundStyle(Ink.secondary).lineLimit(2)
        }
      }
    }
    .task(id: running) {
      guard running else { return }
      while !Task.isCancelled && index < lines.count {
        let words = PrompterText.words(lines[index]).count
        let delay = max(0.6, Double(max(1, words)) * 60 / workspace.speed)
        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        guard running else { return }
        if index + 1 < lines.count {
          move(1)
        } else {
          running = false
          return
        }
      }
    }
    .onChange(of: speech.transcript) {
      guard let next = PrompterText.follow(transcript: speech.transcript, lines: lines, from: index)
      else { return }
      setIndex(next)
    }
  }

  private var reading: some View {
    VStack(spacing: 4) {
      ForEach(max(0, index - 1)..<min(index + 3, lines.count), id: \.self) { line in
        Text(lines[line]).font(
          .system(size: line == index ? 18 : 13, weight: line == index ? .semibold : .medium)
        )
        .foregroundStyle(line == index ? Ink.text : Ink.secondary.opacity(0.75))
        .lineLimit(line == index ? 3 : 1).multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
      }
    }
    .padding(.horizontal, 11)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.black.opacity(0.30), in: RoundedRectangle(cornerRadius: 8))
    .clipped()
  }

  private var controls: some View {
    HStack(spacing: 5) {
      ActionButton(
        title: running ? "Pause" : "Auto-scroll", icon: running ? "pause.fill" : "play.fill",
        tint: accent
      ) {
        speech.stop()
        workspace.pinned = true
        running.toggle()
      }
      ActionButton(
        title: speech.listening ? "Stop voice" : speech.loading ? "Starting…" : "Voice follow",
        icon: speech.listening ? "stop.fill" : "mic"
      ) {
        if speech.listening {
          speech.stop()
        } else {
          running = false
          workspace.pinned = true
          speech.start(context: lines)
        }
      }.disabled(speech.loading)
      GlyphButton(icon: "chevron.left", title: "Previous line", size: 23) { move(-1) }.disabled(
        index == 0)
      GlyphButton(icon: "chevron.right", title: "Next line", size: 23) { move(1) }.disabled(
        index + 1 >= lines.count)
      Spacer(minLength: 1)
      GlassMenu(
        title: "Reading speed", value: "\(Int(workspace.speed)) wpm",
        choices: [80.0, 100, 125, 150, 180, 220].map { speed in
          GlassChoice(title: "\(Int(speed)) words per minute", selected: speed == workspace.speed) {
            workspace.speed = speed
          }
        }
      )
    }
  }

  private func move(_ amount: Int) { setIndex(index + amount) }

  private func setIndex(_ next: Int) {
    let motion: Animation? =
      workspace.reduceMotion || systemReduceMotion ? nil : .easeOut(duration: 0.17)
    withAnimation(motion) { index = max(0, min(lines.count - 1, next)) }
  }
}
