import AppKit
import SwiftUI

struct AppAudioMixerPanel: View {
  let mixer: AppAudioMixer
  let audio: AudioOutputs
  let accent: Color

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Text("Volume mixer").font(.system(size: 13, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
        Spacer()
        if !mixer.levels.isEmpty {
          GlyphButton(icon: "arrow.counterclockwise", title: "Reset all app volumes", size: 23) {
            mixer.resetAll()
          }
        }
      }
      master
      Rectangle().fill(Ink.line).frame(height: 1)
      if !mixer.supported {
        status("Per-app volume requires macOS 15 or later.")
      } else if mixer.rows.isEmpty {
        status(
          mixer.inventoryUnavailable
            ? "Audio apps are unavailable." : "Play audio in an app to see its volume here.")
      } else {
        ScrollView {
          VStack(spacing: 5) {
            ForEach(mixer.rows) { row in
              MixerAppRow(
                row: row, level: mixer.levels[row.id] ?? AppAudioLevel(), accent: accent,
                setVolume: { mixer.setVolume($0, for: row.id) },
                toggleMute: { mixer.toggleMute(row.id) },
                reset: { mixer.reset(row.id) },
                retry: mixer.retry)
            }
          }
          .padding(.horizontal, 3)
          .padding(.vertical, 3)
        }
        .frame(maxHeight: 170)
      }
    }
    .padding(12)
    .frame(width: 324)
    .background(Ink.popover)
    .onAppear { mixer.setVisible(true, output: audio.selected) }
    .onDisappear { mixer.setVisible(false, output: audio.selected) }
  }

  private var master: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 7) {
        Image(systemName: audio.selectedOutput?.icon ?? "speaker.wave.2")
          .font(.system(size: 11, weight: .medium))
          .frame(width: 15)
          .accessibilityHidden(true)
        Text(audio.selectedOutput?.name ?? "System output")
          .font(.system(size: 11, weight: .semibold))
          .lineLimit(1)
          .frame(width: 81, alignment: .leading)
        if audio.volumeControlSupported {
          LiquidSlider(
            title: "System volume",
            value: Binding(
              get: { audio.muted ? 0 : audio.volume }, set: audio.setVolume),
            range: 0...1, step: 0.02, readout: .percentage, accent: accent,
            height: 25, appliesDuringDrag: true
          )
          .id(audio.selected)
          GlyphButton(
            icon: audio.muted ? "speaker.slash.fill" : "speaker.wave.2",
            title: audio.muted ? "Unmute system output" : "Mute system output",
            size: 21, action: audio.toggleMute)
        } else {
          Text(audio.selectedOutput == nil ? "No output" : "Device volume")
            .font(.system(size: 10)).foregroundStyle(Ink.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
      }
      .padding(.horizontal, 7)
      .frame(minHeight: 31)
    }
    .background(Ink.field, in: RoundedRectangle(cornerRadius: 10))
  }

