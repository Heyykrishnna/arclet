import SwiftUI

struct SectionBar: View {
  let selected: WorkspaceTab
  let accent: Color
  let select: (WorkspaceTab) -> Void
  @ViewState private var dragPosition: CGFloat?
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private let sections = WorkspaceTab.allCases
  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.pill)
  }

  var body: some View {
    GeometryReader { proxy in
      let width = proxy.size.width / CGFloat(sections.count)
      let current = CGFloat(sections.firstIndex(of: selected) ?? 0)
      ZStack(alignment: .leading) {
        Capsule()
          .fill(accent.opacity(dragPosition == nil ? 0.13 : 0.20))
          .strokeBorder(accent.opacity(0.26))
          .frame(width: max(0, width - 6), height: 27)
          .offset(x: 3 + (dragPosition ?? current) * width)
          .animation(dragPosition == nil ? motion : nil, value: dragPosition ?? current)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        HStack(spacing: 0) {
          ForEach(sections) { tab in
            Button {
              activate(tab)
            } label: {
              HStack(spacing: 5) {
                Image(systemName: tab.icon).font(.system(size: 12, weight: .medium))
                if tab != .settings {
                  Text(tab.rawValue).font(.system(size: 11, weight: .medium)).lineLimit(1)
                }
              }
              .foregroundStyle(tab == selected ? accent : Ink.secondary)
              .scaleEffect(tab == selected && motion != nil ? 1.03 : 1)
              .animation(motion, value: selected)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .contentShape(Rectangle())
            }
            .buttonStyle(SurfaceButton(accent: accent, radius: 12))
            .accessibilityLabel(tab.rawValue)
            .accessibilityAddTraits(tab == selected ? .isSelected : [])
            .help(tab.rawValue)
          }
        }
      }
      .contentShape(Rectangle())
      .simultaneousGesture(
        DragGesture(minimumDistance: 8)
          .onChanged { gesture in
            guard width > 0 else { return }
            dragPosition = min(
              CGFloat(sections.count - 1), max(0, gesture.location.x / width - 0.5))
          }
          .onEnded { _ in
            guard let position = dragPosition else { return }
            activate(sections[Int(position.rounded())])
            dragPosition = nil
          }
      )
    }
    .frame(height: 30)
  }

  private func activate(_ tab: WorkspaceTab) {
    guard selected != tab else { return }
    select(tab)
    feedback(.selection)
  }
}
