import SwiftUI

struct SectionTrack {
  let widths: [CGFloat]

  var width: CGFloat { widths.reduce(0, +) }

  func center(of index: Int) -> CGFloat {
    widths.prefix(index).reduce(0, +) + widths[index] / 2
  }

  func position(at x: CGFloat) -> CGFloat {
    guard x.isFinite, let last = widths.indices.last else { return 0 }
    for index in 0..<last where x < center(of: index + 1) {
      let left = center(of: index)
      let right = center(of: index + 1)
      return CGFloat(index) + max(0, (x - left) / (right - left))
    }
    return CGFloat(last)
  }

  func lens(at position: CGFloat) -> (center: CGFloat, width: CGFloat) {
    let last = widths.count - 1
    let clamped = min(CGFloat(last), max(0, position))
    let left = Int(clamped)
    let right = min(last, left + 1)
    let blend = clamped - CGFloat(left)
    return (
      center(of: left) + (center(of: right) - center(of: left)) * blend,
      widths[left] + (widths[right] - widths[left]) * blend
    )
  }
}

struct SectionBar: View {
  let selected: WorkspaceTab
  let accent: Color
  var sections = WorkspaceTab.allCases
  var showsLabels = true
  let select: (WorkspaceTab) -> Void
  @ViewState private var dragPosition: CGFloat?
  @ViewState private var lastDragTab: WorkspaceTab?
  @GestureState private var dragging = false
  @FocusState private var focusedTab: WorkspaceTab?
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.pill)
  }

  var body: some View {
    GeometryReader { proxy in
      let width = proxy.size.width / CGFloat(max(1, sections.count))
      let position = dragPosition ?? sections.firstIndex(of: selected).map { CGFloat($0) }
      let highlighted = position.flatMap { index in
        let rounded = Int(index.rounded())
        return sections.indices.contains(rounded) ? sections[rounded] : nil
      }
      ZStack(alignment: .leading) {
        GlassControlChrome(shape: Capsule(), tint: Ink.secondary, strength: 0.04)
        if let position {
          lens(width: width, position: position)
            .animation(dragPosition == nil ? motion : nil, value: position)
        }
        HStack(spacing: 0) {
          ForEach(sections) { tab in
            tabButton(tab, highlighted: highlighted, showTitle: showsLabels && width >= 65)
          }
        }
      }
      .contentShape(Capsule())
      .simultaneousGesture(
        DragGesture(minimumDistance: 8)
          .updating($dragging) { _, active, _ in active = true }
          .onChanged { value in
            guard !sections.isEmpty else { return }
            let next = SectionTrack.position(
              at: value.location.x, cellWidth: width, count: sections.count)
            dragPosition = next
            let tab = sections[Int(next.rounded())]
            if lastDragTab != nil && lastDragTab != tab {
              feedback(.selection)
            }
            lastDragTab = tab
          }
          .onEnded { value in
            guard !sections.isEmpty else { return }
            let destination = SectionTrack.position(
              at: value.location.x, cellWidth: width, count: sections.count)
            let chosen = sections[Int(destination.rounded())]
            if selected == chosen {
              feedback(.snap)
            } else {
              activate(chosen)
            }
            dragPosition = nil
            lastDragTab = nil
          }
      )
      .onChange(of: dragging) { _, active in
        if !active {
          dragPosition = nil
          lastDragTab = nil
        }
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

  private func tabButton(_ tab: WorkspaceTab, highlighted: WorkspaceTab?, showTitle: Bool)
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
