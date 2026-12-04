import Foundation

struct PanelDimensions: Codable, Equatable {
  private(set) var customSize = false
  private var hasCustomSize = false
  private var width = PanelDensity.standard.width
  private var height = PanelDensity.standard.height
  private var compactSideRoom: CGFloat = 41
  private var compactExtension: CGFloat = 0
  private var padding: CGFloat = 24
  private var sectionSpacing: CGFloat = 8

  subscript(_ metric: Metric) -> Double {
    get { metric.clamp(self[keyPath: metric.keyPath]) }
    set { self[keyPath: metric.keyPath] = metric.clamp(newValue) }
  }

  mutating func setCustomSize(_ enabled: Bool, startingFrom density: PanelDensity) {
    if enabled && !hasCustomSize {
      width = density.width
      height = density.height
      hasCustomSize = true
    }
    customSize = enabled
  }

  func expandedSize(for density: PanelDensity) -> CGSize {
    customSize
      ? CGSize(width: self[.width], height: self[.height])
      : CGSize(width: density.width, height: density.height)
  }

  enum Metric {
    case width, height, compactSideRoom, compactExtension, padding, sectionSpacing

    var range: ClosedRange<Double> {
      switch self {
      case .width: 700...1_240
      case .height: 320...640
      case .compactSideRoom: 34...90
      case .compactExtension: 0...20
      case .padding: 12...32
      case .sectionSpacing: 4...12
      }
    }

    fileprivate var keyPath: WritableKeyPath<PanelDimensions, CGFloat> {
