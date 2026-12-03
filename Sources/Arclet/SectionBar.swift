import SwiftUI

enum SectionTrack {
  static func position(at x: CGFloat, cellWidth: CGFloat, count: Int) -> CGFloat {
    guard x.isFinite, cellWidth.isFinite, cellWidth > 0, count > 0 else { return 0 }
    return min(CGFloat(count - 1), max(0, x / cellWidth - 0.5))
  }
}

struct SectionBar: View {
  let selected: WorkspaceTab
  let accent: Color
  let select: (WorkspaceTab) -> Void
  @ViewState private var dragPosition: CGFloat?
  @GestureState private var dragging = false
  @FocusState private var focusedTab: WorkspaceTab?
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
      let position = dragPosition ?? current
      let highlighted = sections[Int(position.rounded())]
      ZStack(alignment: .leading) {
        GlassControlChrome(shape: Capsule(), tint: Ink.secondary, strength: 0.04)
        lens(width: width, position: position)
          .animation(dragPosition == nil ? motion : nil, value: position)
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
