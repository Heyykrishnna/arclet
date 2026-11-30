import SwiftUI

struct GlassField: View {
  let title: String
  let icon: String
  @Binding var text: String
  var submit: () -> Void
  @FocusState private var focused: Bool
  @Environment(\.notchRequestKeyboard) private var requestKeyboard
  @Environment(\.notchSnapshot) private var snapshot
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  var body: some View {
    HStack(spacing: 7) {
      Image(systemName: icon).font(.system(size: 11, weight: .medium))
        .foregroundStyle(focused ? Ink.text : Ink.secondary)
        .accessibilityHidden(true)
      if snapshot {
        Text(text.isEmpty ? title : text)
          .font(.system(size: 12))
          .foregroundStyle(text.isEmpty ? Ink.secondary : Ink.text)
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
      } else {
        TextField(
          title, text: $text,
          prompt: Text(title).foregroundStyle(Ink.secondary)
        )
        .textFieldStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(Ink.text)
        .focused($focused)
        .onChange(of: focused) { if focused { requestKeyboard() } }
        .onSubmit(submit)
      }
    }
    .padding(.horizontal, 9)
    .frame(height: 29)
    .background(RoundedRectangle(cornerRadius: 8).fill(Ink.field))
    .overlay {
      RoundedRectangle(cornerRadius: 8)
        .strokeBorder(focused ? Ink.text.opacity(0.45) : Ink.line)
        .allowsHitTesting(false)
    }
    .animation(
      reducedMotion || systemReducedMotion ? nil : .easeOut(duration: 0.14), value: focused)
  }
}

struct GlassChoice: Identifiable {
  let title: String
  var key: String? = nil
  var icon: String? = nil
  var selected = false
  var disabled = false
  var destructive = false
  let action: () -> Void

  var id: String { key ?? title }
}

