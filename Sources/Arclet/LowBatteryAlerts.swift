enum LowBatteryLevel: Int, CaseIterable {
  case low = 15
  case veryLow = 10
  case critical = 5
}

struct LowBatteryAlerts {
  private var announced: Set<LowBatteryLevel> = []

  mutating func update(_ status: BatteryStatus?) -> LowBatteryLevel? {
    guard let status else { return nil }
    if status.pluggedIn {
      announced = announced.filter { status.percent < $0.rawValue + 2 }
      return nil
    }

    let reached = LowBatteryLevel.allCases.filter { status.percent <= $0.rawValue }
    let next = reached.last { !announced.contains($0) }
    announced.formUnion(reached)
    return next
  }
}
