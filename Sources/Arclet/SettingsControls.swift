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
