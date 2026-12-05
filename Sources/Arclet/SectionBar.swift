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
      let selectedIndex = sections.firstIndex(of: selected)
      let count = CGFloat(max(1, sections.count))
      let labelWidth: CGFloat =
        showsLabels && selectedIndex != nil && proxy.size.width >= count * 29 + 54 ? 54 : 0
      let iconWidth = min(34, max(1, (proxy.size.width - labelWidth) / count))
      let track = SectionTrack(
        widths: sections.indices.map { iconWidth + ($0 == selectedIndex ? labelWidth : 0) })
      let position = dragPosition ?? selectedIndex.map { CGFloat($0) }
      let highlighted = position.flatMap { position in
        let index = Int(position.rounded())
        return sections.indices.contains(index) ? sections[index] : nil
      }
      dock(track, position: position, highlighted: highlighted, showsTitle: labelWidth > 0)
        .frame(maxWidth: .infinity)
    }
    .frame(height: 30)
  }

  private func dock(
    _ track: SectionTrack, position: CGFloat?, highlighted: WorkspaceTab?, showsTitle: Bool
  ) -> some View {
    ZStack(alignment: .leading) {
      GlassControlChrome(shape: Capsule(), tint: Ink.secondary, strength: 0.04)
      if let position {
        let lens = track.lens(at: position)
        let stretch = 1 - abs(position.rounded() - position) * 2
        GlassControlChrome(shape: Capsule(), tint: accent, strength: dragging ? 0.35 : 0.24)
          .liquidFinish(in: Capsule(), tint: accent.opacity(0.22), clear: true)
          .frame(width: max(0, lens.width - 4), height: 25)
          .shadow(color: accent.opacity(dragging ? 0.22 : 0.12), radius: 3)
          .scaleEffect(
            x: dragging && motion != nil ? 1.10 - stretch * 0.05 : 1,
            y: dragging && motion != nil ? 0.89 + stretch * 0.06 : 1
          )
          .offset(x: lens.center - lens.width / 2 + 2)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
      HStack(spacing: 0) {
        ForEach(Array(sections.enumerated()), id: \.element) { index, tab in
          tabButton(tab, highlighted: highlighted, showTitle: showsTitle && tab == selected)
            .frame(width: track.widths[index])
        }
      }
    }
    .frame(width: track.width)
    .contentShape(Capsule())
    .animation(dragPosition == nil ? motion : nil, value: position)
    .animation(dragPosition == nil ? motion : nil, value: selected)
    .simultaneousGesture(
      DragGesture(minimumDistance: 8)
        .updating($dragging) { _, active, _ in active = true }
        .onChanged { value in
          guard !sections.isEmpty else { return }
          let position = track.position(at: value.location.x)
          dragPosition = position
          let tab = sections[Int(position.rounded())]
          if (lastDragTab ?? selected) != tab { feedback(.selection) }
          lastDragTab = tab
        }
        .onEnded { value in
          guard !sections.isEmpty else { return }
          let destination = track.position(at: value.location.x)
          let chosen = sections[Int(destination.rounded())]
          if selected == chosen {
            feedback(.snap)
          } else {
            activate(chosen)
          }
          clearDrag()
        }
    )
    .onChange(of: dragging) { _, active in
      if !active { clearDrag() }
    }
    .onChange(of: sections) { clearDrag() }
  }

  private func clearDrag() {
    dragPosition = nil
    lastDragTab = nil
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
          Text(tab.rawValue)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .transition(.scale(scale: 0.88).combined(with: .opacity))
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
