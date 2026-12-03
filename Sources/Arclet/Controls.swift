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

struct GlassMenu: View {
  let title: String
  var value: String? = nil
  var icon: String? = nil
  var width: CGFloat? = nil
  let choices: [GlassChoice]
  @ViewState private var presented = false
  @Environment(\.notchPopoverChanged) private var popoverChanged
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  var body: some View {
    Button {
      presented.toggle()
      if presented { feedback(.selection) }
    } label: {
      HStack(spacing: 6) {
        if let icon {
          Image(systemName: icon)
            .font(.system(size: 10, weight: .semibold))
        }
        if let value {
          Text(value)
            .font(.system(size: 11, weight: .medium))
            .lineLimit(1)
          if width != nil { Spacer(minLength: 2) }
          Image(systemName: "chevron.down")
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(Ink.secondary)
            .rotationEffect(.degrees(presented ? 180 : 0))
        }
      }
      .foregroundStyle(Ink.text)
      .padding(.horizontal, 8)
      .frame(width: width, height: 25)
      .background {
        let shape = RoundedRectangle(cornerRadius: 7)
        shape.fill(Ink.card.opacity(presented ? 1 : 0.65))
        shape.strokeBorder(Ink.line.opacity(presented ? 1 : 0.76))
      }
      .animation(
        reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control),
        value: presented)
    }
    .buttonStyle(SurfaceButton(selected: presented, radius: 7, restingGlass: false))
    .accessibilityLabel(title)
    .accessibilityValue(value ?? "")
    .popover(isPresented: $presented, arrowEdge: .top) {
      ScrollView {
        VStack(spacing: 1) {
          ForEach(choices) { item in
            Button {
              presented = false
              item.action()
              if !item.selected { feedback(.selection) }
            } label: {
              HStack(spacing: 8) {
                if let icon = item.icon {
                  Image(systemName: icon)
                    .frame(width: 13)
                    .foregroundStyle(Ink.secondary)
                }
                Text(item.title).lineLimit(1)
                Spacer(minLength: 7)
                if item.selected {
                  Image(systemName: "checkmark").font(.system(size: 9, weight: .semibold))
                }
              }
              .font(.system(size: 12, weight: item.selected ? .semibold : .regular))
              .foregroundStyle(item.destructive ? Color(red: 1, green: 0.68, blue: 0.68) : Ink.text)
              .padding(.horizontal, 8)
              .frame(height: 28)
              .contentShape(Rectangle())
            }
            .buttonStyle(SurfaceButton(selected: item.selected, radius: 6, restingGlass: false))
            .accessibilityAddTraits(item.selected ? .isSelected : [])
            .disabled(item.disabled)
          }
        }
        .padding(6)
      }
      .frame(width: max(180, width ?? 0), height: CGFloat(min(7, choices.count) * 29 + 12))
      .background(Ink.popover)
    }
    .onChange(of: presented) { popoverChanged(presented) }
    .onDisappear { if presented { popoverChanged(false) } }
  }
}

struct GlassSegments<Selection: Hashable>: View {
  let title: String
  let choices: [Selection]
  @Binding var selection: Selection
  let label: (Selection) -> String
  @Namespace private var segmentSpace
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.pill)
  }

  var body: some View {
    HStack(spacing: 2) {
      ForEach(choices, id: \.self) { value in
        let selected = value == selection
        Button {
          guard !selected else { return }
          withAnimation(motion) {
            selection = value
          }
          feedback(.selection)
        } label: {
          Text(label(value)).font(.system(size: 10, weight: selected ? .semibold : .medium))
            .foregroundStyle(selected ? Ink.text : Ink.secondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: 21)
            .background {
              if selected {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                  .fill(Ink.text.opacity(0.11))
                  .overlay {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                      .strokeBorder(Ink.line.opacity(0.85), lineWidth: 0.75)
                  }
                  .matchedGeometryEffect(id: "segmentPill", in: segmentSpace)
              }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButton(selected: false, radius: 5, restingGlass: false))
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
    .animation(motion, value: selection)
    .padding(2)
    .background {
      let shape = RoundedRectangle(cornerRadius: 7)
      shape.fill(Ink.field)
      shape.strokeBorder(Ink.line)
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(title)
  }
}

struct GlassToggle: View {
  let title: String
  @Binding var isOn: Bool
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.notchReducedMotion) private var reducedMotion

  var body: some View {
    Button {
      isOn.toggle()
      feedback(.selection)
    } label: {
      Capsule()
        .fill(Ink.text.opacity(isOn ? 0.70 : 0.18))
        .overlay { Capsule().strokeBorder(Ink.line) }
        .overlay {
          Circle().fill(Ink.popover)
            .frame(width: isOn ? 11.5 : 11, height: 11)
            .shadow(color: .black.opacity(0.18), radius: 1.5, y: 0.5)
            .offset(x: isOn ? 7 : -7)
        }
        .frame(width: 29, height: 15)
        .scaleEffect(
          reducedMotion || systemReducedMotion ? 1 : (isOn ? 1.03 : 0.98),
          anchor: .center
        )
        .animation(
          reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.micro), value: isOn
        )
        .frame(width: 44, height: 26, alignment: .trailing)
        .contentShape(Rectangle())
    }
    .buttonStyle(SurfaceButton(restingGlass: false))
    .accessibilityLabel(title)
    .accessibilityValue(isOn ? "On" : "Off")
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}
