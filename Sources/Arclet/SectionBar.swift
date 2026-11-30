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
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control)
  }

