import SwiftUI

struct SettingsSidebarTrack {
  let rows: [SettingsSection: CGRect]

  func section(at y: CGFloat) -> SettingsSection? {
    guard y.isFinite else { return nil }
    return SettingsSection.allCases.filter { rows[$0] != nil }.min {
      abs(y - rows[$0, default: .zero].midY) < abs(y - rows[$1, default: .zero].midY)
    }
  }

  func center(at y: CGFloat) -> CGFloat {
    let centers = rows.values.map(\.midY)
    guard let first = centers.min(), let last = centers.max() else { return y }
    return min(last, max(first, y))
  }
}

struct SettingsSidebar: View {
  @Binding var selection: SettingsSection
  let friction: MotionFriction
  var quit: @MainActor @Sendable () -> Void = {}
  @Namespace private var navigationSpace
  @ViewState private var rows: [SettingsSection: CGRect] = [:]
  @ViewState private var dragCenter: CGFloat?
  @ViewState private var lastDetent: SettingsSection?
  @GestureState private var dragging = false
  @FocusState private var focused: SettingsSection?
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorScheme) private var scheme

  private var motion: Animation? {
    guard !reducedMotion, !systemReducedMotion else { return nil }
    return .spring(
      Spring(
        mass: 0.68 * friction.massScale,
        stiffness: 450 * friction.stiffnessScale,
        damping: 32 * friction.dampingScale))
  }

  var body: some View {
    let shell = RoundedRectangle(cornerRadius: 17, style: .continuous)
    return VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 9) {
        SettingsIconBadge(tint: .blue, size: 29) {
          ArcMark().stroke(.white, style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
            .frame(width: 18, height: 16)
        }
        Text("Arclet")
          .font(.system(size: 18, weight: .semibold))
          .tracking(-0.4)
      }
      .padding(.horizontal, 13)
      .padding(.top, 13)

      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          navigationGroup("Workspace", sections: [.general, .appearance, .layout, .dock, .motion])
          navigationGroup("Features", sections: [.media, .activities, .focus, .tools])
        }
        .coordinateSpace(name: navigationSpace)
        .backgroundPreferenceValue(SettingsSidebarRows.self, highlight)
        .onPreferenceChange(SettingsSidebarRows.self) { rows = $0 }
        .simultaneousGesture(scrub)
        .onChange(of: dragging) { _, active in
          if !active { clearDrag() }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .scrollIndicators(.never)
      .accessibilityElement(children: .contain)
      .accessibilityLabel("Settings categories")

      VStack(spacing: 8) {
        Rectangle()
          .fill(Ink.line.opacity(0.65))
          .frame(height: 1)
          .padding(.horizontal, 4)
        Button {
          feedback(.boundary)
          quit()
        } label: {
          HStack(spacing: 9) {
            SettingsIconBadge(tint: Color(red: 0.96, green: 0.35, blue: 0.34), size: 25) {
              Image(systemName: "power")
                .font(.system(size: 12, weight: .semibold))
            }
            Text("Quit Arclet")
              .font(.system(size: 13, weight: .medium))
              .foregroundStyle(Ink.text)
            Spacer(minLength: 0)
            Text("⌘Q")
              .font(.system(size: 11, weight: .medium, design: .monospaced))
              .foregroundStyle(Ink.secondary)
          }
          .padding(.horizontal, 8)
          .frame(height: 34)
          .contentShape(Rectangle())
        }
        .buttonStyle(
          SurfaceButton(
            accent: Color(red: 0.96, green: 0.35, blue: 0.34), radius: 10, restingGlass: false)
        )
        .accessibilityLabel("Quit Arclet")
        .accessibilityHint("Closes the Arclet app and stops background monitors")
        .help("Quit Arclet (⌘Q)")
      }
      .padding(.horizontal, 8)
      .padding(.bottom, 10)
    }
    .frame(width: 197)
    .background {
      shell.fill(Ink.popover)
      if !reduceTransparency { shell.fill(.regularMaterial) }
      shell.fill(
        LinearGradient(
          colors: [.white.opacity(scheme == .dark ? 0.04 : 0.38), .clear],
          startPoint: .topLeading, endPoint: .bottomTrailing)
      )
      shell.strokeBorder(.white.opacity(scheme == .dark ? 0.12 : 0.76))
    }
    .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.10), radius: 9, x: 2, y: 4)
  }

  @ViewBuilder private func highlight(_ rowFrames: [SettingsSection: CGRect]) -> some View {
    if let selected = rowFrames[selection] {
      let center = dragCenter ?? selected.midY
      let highlighted =
        dragCenter.flatMap { SettingsSidebarTrack(rows: rowFrames).section(at: $0) }
        ?? selection
      RoundedRectangle(cornerRadius: 9, style: .continuous)
        .fill(highlighted.tint.opacity(scheme == .dark ? 0.23 : 0.14))
        .frame(width: selected.width, height: selected.height)
        .offset(x: selected.minX, y: center - selected.height / 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(dragCenter == nil ? motion : nil, value: center)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
  }

  private func navigationGroup(_ title: String, sections: [SettingsSection]) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Ink.secondary)
        .padding(.leading, 9)
        .padding(.bottom, 3)
        .accessibilityAddTraits(.isHeader)
      ForEach(sections) { item in
        Button {
          if dragCenter == nil { select(item) }
        } label: {
          HStack(spacing: 9) {
            SettingsIconBadge(tint: item.tint, size: 25) {
              Image(systemName: item.icon)
                .font(.system(size: 12, weight: .semibold))
            }
            Text(item.rawValue)
              .font(.system(size: 13, weight: selection == item ? .semibold : .medium))
              .foregroundStyle(selection == item ? Ink.text : Ink.secondary)
            Spacer(minLength: 0)
            if focused == item {
              Capsule().fill(item.tint)
                .frame(width: 3, height: 11)
                .accessibilityHidden(true)
            }
          }
          .padding(.horizontal, 8)
          .frame(height: 33)
          .contentShape(Rectangle())
          .background {
            GeometryReader { proxy in
              Color.clear.preference(
                key: SettingsSidebarRows.self,
                value: [item: proxy.frame(in: .named(navigationSpace))])
            }
          }
        }
        .buttonStyle(.plain)
        .focusable()
        .focusEffectDisabled()
        .focused($focused, equals: item)
        .onKeyPress(.upArrow) { move(from: item, by: -1) }
        .onKeyPress(.downArrow) { move(from: item, by: 1) }
        .accessibilityAddTraits(selection == item ? .isSelected : [])
      }
    }
  }

  private var scrub: some Gesture {
    DragGesture(minimumDistance: 5, coordinateSpace: .named(navigationSpace))
      .updating($dragging) { _, active, _ in active = true }
      .onChanged { value in
        guard let row = rows[selection], row.contains(value.startLocation) else { return }
        let track = SettingsSidebarTrack(rows: rows)
        let center = track.center(at: row.midY + value.translation.height)
        dragCenter = center
        let destination = track.section(at: center)
        if destination != (lastDetent ?? selection) { feedback(.sliderStep) }
        lastDetent = destination
      }
      .onEnded { _ in
        guard let dragCenter else { return }
        if let destination = SettingsSidebarTrack(rows: rows).section(at: dragCenter) {
          selection = destination
          if focused != nil { focused = destination }
          feedback(.snap)
        }
        clearDrag()
      }
  }

  private func clearDrag() {
    dragCenter = nil
    lastDetent = nil
  }

  private func select(_ item: SettingsSection) {
    guard selection != item else { return }
    selection = item
    feedback(.selection)
  }

  private func move(from item: SettingsSection, by delta: Int) -> KeyPress.Result {
    let sections = SettingsSection.allCases
    guard let index = sections.firstIndex(of: item), sections.indices.contains(index + delta)
    else { return .handled }
    let destination = sections[index + delta]
    focused = destination
    select(destination)
    return .handled
  }
}

private struct SettingsSidebarRows: PreferenceKey {
  static let defaultValue: [SettingsSection: CGRect] = [:]

  static func reduce(
    value: inout [SettingsSection: CGRect], nextValue: () -> [SettingsSection: CGRect]
  ) {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}
