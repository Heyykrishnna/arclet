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

