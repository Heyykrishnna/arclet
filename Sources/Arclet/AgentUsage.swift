import Foundation

enum AgentProvider: String, CaseIterable, Identifiable, Sendable {
  case codex = "Codex"
  case claude = "Claude"

  var id: Self { self }

  var applicationID: String {
    switch self {
    case .codex: "com.openai.codex"
    case .claude: "com.anthropic.claudefordesktop"
    }
  }
}

struct AgentUsageDay: Equatable, Identifiable, Sendable {
  let date: Date
  let tokens: Int?
  var id: Date { date }
}

struct AgentRateWindow: Codable, Equatable, Identifiable, Sendable {
  let id: String
  let label: String
  let usedPercent: Double
  let resetsAt: Date?

  init?(id: String, label: String, usedPercent: Double?, resetsAt: Double?) {
    guard let usedPercent, usedPercent.isFinite, usedPercent >= 0 else { return nil }
    self.id = id
    self.label = label
    self.usedPercent = usedPercent
    self.resetsAt = resetsAt.flatMap { value in
      value.isFinite && value > 0 ? Date(timeIntervalSince1970: value) : nil
    }
  }

  var remaining: Double { min(100, max(0, 100 - usedPercent)) }

  func elapsed(at now: Date) -> Bool { resetsAt.map { $0 <= now } ?? false }

  var classification: AgentWindowClassification {
    let lower = label.lowercased()
    let identifier = id.lowercased()
    if lower.contains("5-hour") || identifier.contains("5h") {
      return .fiveHour
    }
    if lower.contains("weekly") || lower.contains("week") || identifier.contains("week") {
      return .weekly
    }
    if lower.contains("daily") {
      return .custom(duration: 86_400)
    }
    if let hours = Self.numericUnit(in: lower, suffix: "-hour") {
      return .custom(duration: TimeInterval(hours * 3_600))
    }
    if let minutes = Self.numericUnit(in: lower, suffix: "-minute") {
      return .custom(duration: TimeInterval(minutes * 60))
    }
    return .weekly
  }

  func resetLevel(at now: Date) -> ResetCountdownLevel? {
    guard let resetsAt else { return nil }
    let remaining = max(0, resetsAt.timeIntervalSince(now))
    switch classification {
    case .fiveHour:
      if remaining >= 12_600 { return .freshGreen }
      if remaining >= 9_000 { return .softGreen }
      if remaining >= 5_400 { return .warmYellow }
      if remaining >= 2_700 { return .amberYellow }
      if remaining >= 900 { return .coralRed }
      return .urgentRed
    case .weekly:
      if remaining >= 5 * 86_400 { return .freshGreen }
      if remaining >= 3.5 * 86_400 { return .softGreen }
      if remaining >= 2 * 86_400 { return .warmYellow }
      if remaining >= 86_400 { return .amberYellow }
      if remaining >= 6 * 3_600 { return .coralRed }
      return .urgentRed
    case .custom(let duration):
      let fraction = remaining / max(1, duration)
      if fraction >= 0.70 { return .freshGreen }
      if fraction >= 0.50 { return .softGreen }
      if fraction >= 0.30 { return .warmYellow }
      if fraction >= 0.15 { return .amberYellow }
      if fraction >= 0.05 { return .coralRed }
      return .urgentRed
    }
  }

  private static func numericUnit(in text: String, suffix: String) -> Int? {
    guard let range = text.range(of: suffix) else { return nil }
    let prefix = text[..<range.lowerBound]
    let digits = String(prefix.reversed().prefix(while: \.isNumber).reversed())
    return digits.isEmpty ? nil : Int(digits)
  }
}

enum AgentWindowClassification: Equatable, Sendable {
  case fiveHour
  case weekly
  case custom(duration: TimeInterval)
}

enum ResetCountdownLevel: String, CaseIterable, Equatable, Sendable {
  case freshGreen
  case softGreen
  case warmYellow
  case amberYellow
  case coralRed
  case urgentRed
}

struct AgentTokenUsage: Codable, Equatable, Sendable {
  let label: String
  let input: Int?
  let output: Int?
  let cached: Int?
  let reasoning: Int?
  let total: Int?

  init?(
    label: String, input: Int?, output: Int?, cached: Int? = nil, reasoning: Int? = nil,
    total: Int? = nil
  ) {
    self.label = label
    self.input = Self.count(input)
    self.output = Self.count(output)
    self.cached = Self.count(cached)
    self.reasoning = Self.count(reasoning)
    self.total = Self.count(total)
    guard
      [self.input, self.output, self.cached, self.reasoning, self.total].contains(where: {
        $0 != nil
      })
    else { return nil }
  }

  static func count(_ value: Int?) -> Int? {
    value.flatMap { (0...1_000_000_000_000).contains($0) ? $0 : nil }
  }

  static func sum(_ values: Int?...) -> Int? {
    let counts = values.compactMap(count)
    return counts.isEmpty ? nil : counts.reduce(0, +)
  }
}

struct AgentSessionUsage: Codable, Equatable, Sendable {
  let model: String?
  let modelID: String?
  let effort: String?
  let sampledAt: Date
  let tokens: AgentTokenUsage?
  let contextCapacity: Int?
  let contextRemaining: Int?
  let contextRemainingPercent: Double?
  let windows: [AgentRateWindow]
}

struct AgentContextUsage: Equatable {
  let capacity: Int?
  let remaining: Int?
  let remainingFraction: Double

  init?(session: AgentSessionUsage?) {
    guard let session else { return nil }
    capacity = session.contextCapacity.flatMap { $0 > 0 ? $0 : nil }
    if let capacity, let remaining = session.contextRemaining, remaining >= 0 {
      self.remaining = min(remaining, capacity)
      remainingFraction = Double(min(remaining, capacity)) / Double(capacity)
    } else if let percent = session.contextRemainingPercent, (0...100).contains(percent) {
      remaining = nil
      remainingFraction = percent / 100
    } else {
      return nil
    }
  }

  var usedFraction: Double { 1 - remainingFraction }
  var used: Int? {
    guard let capacity, let remaining else { return nil }
    return capacity - remaining
  }
}

struct CodexAccountUsage: Equatable, Sendable {
  let sampledAt: Date
  let windows: [AgentRateWindow]?
  let plan: String?
  let todayTokens: Int?
  let lifetimeTokens: Int?
  let resetCredits: Int?
}

struct ClaudeAccountUsage: Equatable, Sendable {
  let sampledAt: Date
  let windows: [AgentRateWindow]
  let plan: String?

  struct Organization: Equatable, Sendable {
    let uuid: String
    let plan: String?
  }

  static func selectOrganization(from data: Data) -> Organization? {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard let items = try? decoder.decode([OrganizationPayload].self, from: data),
      !items.isEmpty
    else { return nil }
    let ranked = items.compactMap { item -> (score: Int, org: Organization)? in
      guard let uuid = AgentUsageText.clean(item.uuid) else { return nil }
      let caps = Set(item.capabilities ?? [])
      let tier = item.rateLimitTier?.lowercased() ?? ""
      let plan: String?
      let tierScore: Int
      if caps.contains("claude_max") || tier.contains("max") {
        plan = "Max"
        tierScore = 40
      } else if caps.contains("raven_enterprise") {
        plan = "Enterprise"
        tierScore = 35
      } else if caps.contains("raven") {
        plan = "Team"
        tierScore = 30
      } else if caps.contains("claude_pro") || tier.contains("pro") {
        plan = "Pro"
        tierScore = 20
      } else if item.billingType == "stripe_subscription" {
        plan = "Pro"
        tierScore = 10
      } else {
        plan = caps.contains("chat") ? "Free" : nil
        tierScore = 0
      }
      let chatScore = caps.contains("chat") ? 100 : 0
      return (chatScore + tierScore, Organization(uuid: uuid, plan: plan))
    }
    return ranked.max { $0.score < $1.score }?.org
  }

  static func parseUsage(_ data: Data, plan: String?, sampledAt: Date = .now) -> ClaudeAccountUsage?
  {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard let payload = try? decoder.decode(UsagePayload.self, from: data) else { return nil }
    let parser = ISO8601DateFormatter()
    let pairs: [(id: String, label: String, window: UsagePayload.Window?)] = [
      ("claude-5h", "5-hour", payload.fiveHour),
      ("claude-week", "Weekly", payload.sevenDay),
    ]
    let windows: [AgentRateWindow] = pairs.compactMap { id, label, entry in
      guard let entry else { return nil }
      let resetsAt = entry.resetsAt?.timestamp(using: parser)
      return AgentRateWindow(
        id: id, label: label, usedPercent: entry.utilization, resetsAt: resetsAt)
    }
    return ClaudeAccountUsage(sampledAt: sampledAt, windows: windows, plan: plan)
  }

  private struct OrganizationPayload: Decodable {
    let uuid: String?
    let capabilities: [String]?
    let rateLimitTier: String?
    let billingType: String?
  }

  private struct UsagePayload: Decodable {
    let fiveHour: Window?
    let sevenDay: Window?

    struct Window: Decodable {
      let utilization: Double?
      let resetsAt: ResetTimestamp?
    }

    enum ResetTimestamp: Decodable {
      case text(String)
      case number(Double)

      init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
          self = .number(number)
          return
        }
        self = .text(try container.decode(String.self))
      }

      func timestamp(using parser: ISO8601DateFormatter) -> Double? {
        switch self {
        case .number(let value):
          return value
        case .text(let value):
          return AgentUsageText.timestamp(value, using: parser)?.timeIntervalSince1970
        }
      }
    }
  }
}

enum AgentUsageText {
  static func clean(_ value: String?) -> String? {
    guard let value else { return nil }
    let cleaned = String(
      value.unicodeScalars.filter {
        !CharacterSet.controlCharacters.contains($0)
      }
    )
    .trimmingCharacters(in: .whitespacesAndNewlines)
    return cleaned.isEmpty ? nil : String(cleaned.prefix(80))
  }

  static func modelName(_ value: String?) -> String? {
    guard let id = clean(value), id != "<synthetic>" else { return nil }
    if id.hasPrefix("gpt-") { return "GPT-" + id.dropFirst(4) }
    if id.hasPrefix("claude-") {
      let parts = id.dropFirst(7).split(separator: "-")
      if let family = parts.first, ["opus", "sonnet", "haiku"].contains(String(family)) {
        let version = parts.dropFirst().prefix { $0.count < 4 && $0.allSatisfy(\.isNumber) }
        if !version.isEmpty {
          return "Claude \(family.capitalized) \(version.joined(separator: "."))"
        }
      }
    }
    return id
  }

  static func timestamp(_ value: String, using parser: ISO8601DateFormatter) -> Date? {
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let exact = parser.date(from: value) { return exact }
    parser.formatOptions = [.withInternetDateTime]
    return parser.date(from: value)
  }
}

struct CodexLimitBucket: Decodable, Sendable {
  let limitId: String?
  let limitName: String?
  let primary: Window?
  let secondary: Window?
  let planType: String?

  struct Window: Decodable, Sendable {
    let usedPercent: Double?
    let windowDurationMins: Int?
    let windowMinutes: Int?
    let resetsAt: Double?
  }

  func windows(fallbackID: String = "codex", includeBucket: Bool = false) -> [AgentRateWindow] {
    let id = AgentUsageText.clean(limitId) ?? fallbackID
    let bucket = AgentUsageText.clean(limitName) ?? id
    return [primary, secondary].enumerated().compactMap { index, window in
      guard let window else { return nil }
      let name: String
      switch window.windowDurationMins ?? window.windowMinutes {
      case 300: name = "5-hour"
      case 1_440: name = "Daily"
      case 10_080: name = "Weekly"
      case let minutes? where minutes > 0 && minutes.isMultiple(of: 60):
        name = "\(minutes / 60)-hour"
      case let minutes? where minutes > 0: name = "\(minutes)-minute"
      default: name = index == 0 ? "Current window" : "Longer window"
      }
      let label = includeBucket && id != "codex" ? "\(bucket) · \(name)" : name
      return AgentRateWindow(
        id: "\(id)-\(index)", label: label, usedPercent: window.usedPercent,
        resetsAt: window.resetsAt)
    }
  }
}
