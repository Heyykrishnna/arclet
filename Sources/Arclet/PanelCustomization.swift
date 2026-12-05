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
      switch self {
      case .width: \.width
      case .height: \.height
      case .compactSideRoom: \.compactSideRoom
      case .compactExtension: \.compactExtension
      case .padding: \.padding
      case .sectionSpacing: \.sectionSpacing
      }
    }

    fileprivate func clamp(_ value: CGFloat) -> Double {
      guard value.isFinite else { return range.lowerBound }
      let precision: Double = self == .compactSideRoom ? 2 : 1
      return min(range.upperBound, max(range.lowerBound, (value * precision).rounded() / precision))
    }
  }
}

struct PanelCustomization: Codable, Equatable {
  var dimensions = PanelDimensions()
  var showsDockLabels = true
  var hiddenDockTabs: Set<WorkspaceTab> = []
  var compactItems = Set(CompactItem.allCases)

  private enum CodingKeys: String, CodingKey {
    case dimensions, showsDockLabels, hiddenDockTabs, compactItems
  }

  init() {}

  init(from decoder: Decoder) throws {
    let saved = try decoder.container(keyedBy: CodingKeys.self)
    dimensions = try saved.decodeIfPresent(PanelDimensions.self, forKey: .dimensions) ?? dimensions
    showsDockLabels =
      try saved.decodeIfPresent(Bool.self, forKey: .showsDockLabels) ?? showsDockLabels
    let hidden = try saved.decodeIfPresent([String].self, forKey: .hiddenDockTabs) ?? []
    hiddenDockTabs = Set(hidden.compactMap(WorkspaceTab.init(rawValue:)))
    compactItems =
      try saved.decodeIfPresent(Set<CompactItem>.self, forKey: .compactItems) ?? compactItems
  }
  var dockTabs: [WorkspaceTab] {
    WorkspaceTab.allCases.filter { $0 == .home || $0 == .settings || !hiddenDockTabs.contains($0) }
  }
}

enum CompactItem: String, CaseIterable, Codable, Identifiable {
  case playback = "Now playing"
  case timer = "Focus timer"
  case stopwatch = "Stopwatch"
  case volume = "Volume indicator"
  case power = "Charger animation"
  case bluetooth = "Bluetooth audio notice"
  case brightness = "Brightness indicator"

  var id: Self { self }
}

enum CompactIndicator: Equatable {
  case power(PowerHUDState)
  case calendar(UpcomingEventCountdown)
  case volume, timer, stopwatch
  case playback(Track)
}
