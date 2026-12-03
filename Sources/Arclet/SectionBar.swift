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
            tabButton(tab, highlighted: highlighted, showTitle: width >= 65)
          }
        }
      }
      .contentShape(Capsule())
      .simultaneousGesture(
        DragGesture(minimumDistance: 8)
          .updating($dragging) { _, active, _ in active = true }
          .onChanged { value in
            dragPosition = SectionTrack.position(
              at: value.location.x, cellWidth: width, count: sections.count)
          }
          .onEnded { value in
            let destination = SectionTrack.position(
              at: value.location.x, cellWidth: width, count: sections.count)
            activate(sections[Int(destination.rounded())])
            dragPosition = nil
          }
      )
      .onChange(of: dragging) { _, active in
        if !active { dragPosition = nil }
      }
    }
    .frame(height: 30)
  }

  private func lens(width: CGFloat, position: CGFloat) -> some View {
    GlassControlChrome(shape: Capsule(), tint: accent, strength: dragPosition == nil ? 0.26 : 0.34)
      .frame(width: max(0, width - 6), height: 24)
      .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
      .scaleEffect(
        x: motion != nil && dragPosition != nil ? 1.07 : 1,
        y: motion != nil && dragPosition != nil ? 0.94 : 1
      )
      .offset(x: 3 + position * width)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }

  private func tabButton(_ tab: WorkspaceTab, highlighted: WorkspaceTab, showTitle: Bool)
    -> some View
  {
    Button {
      activate(tab)
    } label: {
      HStack(spacing: 4) {
        Image(systemName: tab.icon)
          .font(.system(size: 11, weight: .semibold))
          .scaleEffect(motion != nil && tab == highlighted ? 1.08 : 1)
        if showTitle {
          Text(tab.rawValue).font(.system(size: 10, weight: .medium)).lineLimit(1)
        }
      }
      .animation(motion, value: highlighted)
      .foregroundStyle(tab == highlighted ? Ink.text : Ink.secondary)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .overlay(alignment: .bottom) {
        if focusedTab == tab {
          Capsule()
            .fill(Ink.text.opacity(0.88))
            .frame(width: 10, height: 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(SurfaceButton(accent: accent, radius: 13, restingGlass: false))
    .focusable()
    .focusEffectDisabled()
    .focused($focusedTab, equals: tab)
    .onKeyPress(.leftArrow) { move(from: tab, by: -1) }
    .onKeyPress(.rightArrow) { move(from: tab, by: 1) }
    .onKeyPress(.return) {
      activate(tab)
      return .handled
    }
    .accessibilityLabel(tab.rawValue)
    .accessibilityAddTraits(tab == selected ? .isSelected : [])
    .help(tab.rawValue)
  }

  private func move(from tab: WorkspaceTab, by step: Int) -> KeyPress.Result {
    guard let index = sections.firstIndex(of: tab), sections.indices.contains(index + step) else {
      return .handled
    }
    let destination = sections[index + step]
    focusedTab = destination
    activate(destination)
    return .handled
  }

  private func activate(_ tab: WorkspaceTab) {
    guard selected != tab else { return }
    select(tab)
    feedback(.selection)
  }
}
