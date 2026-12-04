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

  private func status(_ text: String) -> some View {
    Text(text).font(.system(size: 11)).foregroundStyle(Ink.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }
}

struct MixerAppRow: View {
  let row: AppAudioRow
  let level: AppAudioLevel
  let accent: Color
  let setVolume: @MainActor @Sendable (Double) -> Void
  let toggleMute: () -> Void
  let reset: () -> Void
  let retry: () -> Void
  @ViewState private var icon: NSImage?

  private var issue: AppAudioIssue? {
    if case .issue(let value) = row.status { return value }
    return nil
  }

  private var muted: Bool { issue == nil && (level.muted || level.percent == 0) }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 7) {
        Group {
          if let icon {
            Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
          } else {
            Image(systemName: "app.fill").font(.system(size: 12))
          }
        }
        .frame(width: 15, height: 15)
        .accessibilityHidden(true)
        Text(row.app.name).font(.system(size: 11, weight: .medium))
          .lineLimit(1)
          .frame(width: 81, alignment: .leading)
          .help(row.app.name)
        LiquidSlider(
          title: "\(row.app.name) volume",
          value: Binding(
            get: { issue != nil ? 1 : level.muted ? 0 : Double(level.percent) / 100 },
            set: setVolume),
          range: 0...1, step: 0.01, increment: 0.05, readout: .percentage, accent: accent,
          height: 25, appliesDuringDrag: true
        )
        .disabled(issue != nil)
        if let issue {
          GlyphButton(
            icon: level.isDefault ? "exclamationmark.circle" : "arrow.clockwise",
            title: level.isDefault ? "Volume unavailable" : "Retry \(row.app.name) audio",
            size: 21, action: retry
          ).disabled(level.isDefault)
            .help(issue.localizedDescription)
        } else {
          GlyphButton(
            icon: muted ? "speaker.slash.fill" : "speaker.wave.2",
            title: muted ? "Unmute \(row.app.name)" : "Mute \(row.app.name)",
            color: muted ? accent : Ink.secondary,
            size: 21, action: toggleMute)
        }
      }
      .frame(minHeight: 29)
      if row.status == .waiting || row.status == .checking || issue != nil {
        HStack {
          Text(
            issue?.localizedDescription
              ?? (row.status == .waiting ? "Waiting for audio" : "Connecting audio…")
          )
          .font(.system(size: 9))
          .foregroundStyle(Ink.secondary)
          .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 2)
          if !level.isDefault {
            Button("Reset", action: reset)
              .font(.system(size: 9, weight: .medium))
              .buttonStyle(SurfaceButton(accent: accent, restingGlass: false))
          }
        }
        .padding(.bottom, 4)
      }
    }
    .padding(.horizontal, 7)
    .background(Ink.field.opacity(0.74), in: RoundedRectangle(cornerRadius: 10))
    .task(id: row.app.bundlePath) {
      icon = NSWorkspace.shared.icon(forFile: row.app.bundlePath)
    }
  }
}
