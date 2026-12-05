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
