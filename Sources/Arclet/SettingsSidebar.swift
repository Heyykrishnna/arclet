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
