import SwiftUI

struct SettingsGroup<Content: View>: View {
  let title: String
  let icon: String
  @ViewBuilder let content: () -> Content
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast

  init(_ title: String, icon: String, @ViewBuilder content: @escaping () -> Content) {
    self.title = title
    self.icon = icon
    self.content = content
  }

  var body: some View {
    let surface = RoundedRectangle(cornerRadius: 15, style: .continuous)
    let dark = scheme == .dark
    return VStack(alignment: .leading, spacing: 8) {
      Label(title, systemImage: icon)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(Ink.secondary)
        .accessibilityAddTraits(.isHeader)
      VStack(spacing: 0, content: content)
        .background {
          surface.fill(
            LinearGradient(
              colors: [Ink.card, Ink.card.opacity(dark ? 0.70 : 0.48)],
              startPoint: .topLeading, endPoint: .bottomTrailing)
          )
          .shadow(color: .black.opacity(dark ? 0.22 : 0.07), radius: 9, y: 4)
        }
        .overlay {
          surface.strokeBorder(
            LinearGradient(
              colors: [.white.opacity(dark ? 0.13 : 0.86), Ink.line],
              startPoint: .topLeading, endPoint: .bottomTrailing
            ), lineWidth: contrast == .increased ? 1.3 : 1
          )
          .allowsHitTesting(false)
        }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct SettingsRow<Content: View>: View {
  let title: String
  let icon: String?
  let detail: String?
  @ViewBuilder let content: () -> Content

  init(
    _ title: String, icon: String? = nil, detail: String? = nil,
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.title = title
    self.icon = icon
    self.detail = detail
    self.content = content
  }

  var body: some View {
    HStack(spacing: 8) {
      if let icon {
        Image(systemName: icon)
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(Ink.secondary)
          .frame(width: 17)
          .accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 3) {
        Text(title).font(.system(size: 13)).lineLimit(2)
        if let detail {
          Text(detail).font(.system(size: 11)).foregroundStyle(Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 8)
      content()
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 7)
    .frame(minHeight: 44)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Ink.line.opacity(0.58))
        .frame(height: 1)
        .padding(.horizontal, 13)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
  }
}

struct SettingsToggle: View {
  let title: String
  var icon: String?
  var detail: String?
  @Binding var isOn: Bool

  var body: some View {
    SettingsRow(title, icon: icon, detail: detail) {
      Toggle(title, isOn: $isOn)
        .labelsHidden()
        .toggleStyle(SettingsSwitchStyle())
    }
  }
}

struct SettingsChoiceTile<Symbol: View>: View {
  let title: String
  let selected: Bool
  let tint: Color
  var symbolHeight: CGFloat = 22
  @ViewBuilder let symbol: () -> Symbol
  let action: () -> Void
  @Environment(\.notchFeedback) private var feedback

  var body: some View {
    Button {
      guard !selected else { return }
      action()
      feedback(.snap)
    } label: {
      VStack(spacing: 6) {
        symbol().frame(height: symbolHeight).accessibilityHidden(true)
        Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
      }
      .foregroundStyle(selected ? tint : Ink.secondary)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 10)
      .background(
        (selected ? tint : Ink.text).opacity(selected ? 0.19 : 0.055),
        in: RoundedRectangle(cornerRadius: 9)
      )
      .contentShape(RoundedRectangle(cornerRadius: 9))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct SettingsIconBadge<Glyph: View>: View {
  let tint: Color
  let size: CGFloat
  @ViewBuilder let glyph: () -> Glyph
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
    return glyph()
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      .background {
        shape.fill(tint)
        shape.fill(
          LinearGradient(
            colors: [.white.opacity(0.21), .clear, .black.opacity(0.15)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        shape.strokeBorder(.white.opacity(0.20), lineWidth: 0.75)
      }
      .shadow(color: tint.opacity(scheme == .dark ? 0.23 : 0.25), radius: 3, y: 1.5)
      .accessibilityHidden(true)
  }
}
