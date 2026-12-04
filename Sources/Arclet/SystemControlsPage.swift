import SwiftUI

struct SystemControlsPage: View {
  let workspace: Workspace
  let accent: Color

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text("System controls").font(.system(size: 15, weight: .semibold))
      control("Sound", icon: workspace.audio.muted ? "speaker.slash.fill" : "speaker.wave.2.fill") {
        if workspace.audio.volumeControlSupported {
          LiquidSlider(
            title: "System volume",
            value: Binding(
              get: { workspace.audio.muted ? 0 : workspace.audio.volume },
              set: workspace.audio.setVolume),
            range: 0...1, step: 0.02, readout: .percentage, accent: accent)
          GlyphButton(
            icon: workspace.audio.muted ? "speaker.wave.2" : "speaker.slash",
            title: workspace.audio.muted ? "Unmute output" : "Mute output", size: 22,
            action: workspace.audio.toggleMute)
        } else {
          status("Controlled by the audio device")
        }
      }
      control("Brightness", icon: "sun.max") {
        if let level = workspace.brightness.level {
          LiquidSlider(
            title: "Display brightness",
            value: Binding(
              get: { workspace.brightness.level ?? level }, set: workspace.brightness.set),
            range: 0...1, step: 0.01, increment: 0.05, readout: .percentage, accent: accent)
        } else {
          status("Unavailable for this display")
        }
      }
      if let message = workspace.brightness.message { status(message) }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func control<Content: View>(
    _ title: String, icon: String, @ViewBuilder content: () -> Content
  ) -> some View {
    HStack(spacing: 8) {
      Label(title, systemImage: icon).font(.system(size: 12, weight: .medium))
        .frame(width: 100, alignment: .leading)
      Spacer(minLength: 4)
      content()
    }
    .padding(.horizontal, 10)
    .frame(height: 36)
    .background(Ink.field, in: RoundedRectangle(cornerRadius: 10))
  }

  private func status(_ text: String) -> some View {
    Text(text).font(.system(size: 10)).foregroundStyle(Ink.secondary)
  }
}
