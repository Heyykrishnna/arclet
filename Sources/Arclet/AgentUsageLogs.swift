import Foundation

struct AgentUsagePaths: Sendable {
  let codexHome: URL
  let claudeHome: URL
  let claudeSnapshot: URL
  let claudeDesktopUsage: URL

  init(
    home: URL = FileManager.default.homeDirectoryForCurrentUser,
    environment: [String: String] = ProcessInfo.processInfo.environment,
    support: URL = URL.applicationSupportDirectory
  ) {
    func configuration(_ key: String, fallback: String) -> URL {
      if let override = environment[key], override.hasPrefix("/") {
        return URL(fileURLWithPath: override, isDirectory: true)
      }
      return home.appendingPathComponent(fallback, isDirectory: true)
    }
    codexHome = configuration("CODEX_HOME", fallback: ".codex")
    claudeHome = configuration("CLAUDE_CONFIG_DIR", fallback: ".claude")
    claudeSnapshot = support.appendingPathComponent("Arclet/AgentUsage/Claude.json")
    claudeDesktopUsage = support.appendingPathComponent("Claude/plan-usage-history.json")
  }
}

struct AgentLocalUsage: Sendable {
  let codex: AgentSessionUsage?
  let claude: AgentSessionUsage?
  let claudeBridge: ClaudeUsageBridge.State

  static func read(paths: AgentUsagePaths, executable: URL?) -> AgentLocalUsage {
    let claudeBridge = ClaudeUsageBridge(paths: paths, executable: executable)
    let bridgeState = claudeBridge.state()
    let bridge = claudeBridge.snapshot()
    let fallback = AgentUsageLogs.recent(in: paths.claudeHome.appendingPathComponent("projects"))
      .compactMap { AgentUsageLogs.claude($0) }
      .max { $0.sampledAt < $1.sampledAt }
    let desktopUsage = AgentUsageLogs.claudeDesktopPlanUsage(paths.claudeDesktopUsage)
    let claude = selectClaudeUsage(
      bridge: bridge, fallback: fallback ?? desktopUsage, desktopUsage: desktopUsage)
    let codex = AgentUsageLogs.recent(in: paths.codexHome.appendingPathComponent("sessions"))
      .compactMap { AgentUsageLogs.codex($0) }
      .max { $0.sampledAt < $1.sampledAt }
    return AgentLocalUsage(codex: codex, claude: claude, claudeBridge: bridgeState)
  }

  static func selectClaudeUsage(
    bridge: AgentSessionUsage?, fallback: AgentSessionUsage?,
    desktopUsage: AgentSessionUsage? = nil, now: Date = .now
  ) -> AgentSessionUsage? {
    let resolved: AgentSessionUsage?
    if let bridge, let fallback {
      if bridge.sampledAt >= fallback.sampledAt {
        resolved = bridge
      } else {
        let activeWindows = bridge.windows.filter { !$0.elapsed(at: now) }
        resolved = AgentSessionUsage(
          model: fallback.model,
          modelID: fallback.modelID,
          effort: fallback.effort,
          sampledAt: fallback.sampledAt,
          tokens: fallback.tokens,
          contextCapacity: fallback.contextCapacity,
          contextRemaining: fallback.contextRemaining,
          contextRemainingPercent: fallback.contextRemainingPercent,
          windows: activeWindows)
      }
    } else {
      resolved = bridge ?? fallback
    }
    guard let resolved else { return desktopUsage }
    let activeWindows = resolved.windows.filter { !$0.elapsed(at: now) }
    if !activeWindows.isEmpty { return resolved }
    guard let desktopUsage, !desktopUsage.windows.isEmpty else { return resolved }
    return AgentSessionUsage(
      model: resolved.model,
      modelID: resolved.modelID,
      effort: resolved.effort,
      sampledAt: max(resolved.sampledAt, desktopUsage.sampledAt),
      tokens: resolved.tokens,
      contextCapacity: resolved.contextCapacity,
      contextRemaining: resolved.contextRemaining,
      contextRemainingPercent: resolved.contextRemainingPercent,
      windows: desktopUsage.windows)
  }
}

enum AgentUsageLogs {
  private static let tailBytes = 2_097_152
  private static let maximumEntries = 32_000

  static func recent(in directory: URL, limit: Int = 6, since: Date = .distantPast) -> [URL] {
    let keys: Set<URLResourceKey> = [
      .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey,
    ]
    guard
      let entries = FileManager.default.enumerator(
        at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
    else { return [] }
    var candidates: [(url: URL, date: Date)] = []
    for item in entries.prefix(maximumEntries) {
      guard let url = item as? URL, url.pathExtension == "jsonl",
        let values = try? url.resourceValues(forKeys: keys),
        values.isRegularFile == true, values.isSymbolicLink != true,
        let modified = values.contentModificationDate, modified >= since
      else { continue }
      candidates.append((url, modified))
    }
    return candidates.sorted { $0.date > $1.date }.prefix(limit).map(\.url)
  }

  static func codex(_ url: URL) -> AgentSessionUsage? {
    guard let data = tail(url) else { return nil }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let dates = ISO8601DateFormatter()
    var model: String?
    var usage: CodexEvent.Payload.Info?
    var windows: [AgentRateWindow] = []
    var snapshot: AgentSessionUsage?
    for line in data.split(separator: 0x0A) {
      guard mentions(line, ["\"turn_context\"", "\"token_count\""]),
        let event = try? decoder.decode(CodexEvent.self, from: Data(line))
      else { continue }
      if event.type == "turn_context" {
        model = AgentUsageText.modelName(event.payload.model)
      } else if event.type == "event_msg", event.payload.type == "token_count",
        let date = AgentUsageText.timestamp(event.timestamp, using: dates)
      {
        if let info = event.payload.info { usage = info }
        if let rate = event.payload.rateLimits {
          let freshWindows = rate.windows()
          if !freshWindows.isEmpty { windows = freshWindows }
        }
        let counts = usage?.totalTokenUsage?.summary(label: "Session tokens")
        let capacity = AgentTokenUsage.count(usage?.modelContextWindow).flatMap {
          $0 > 0 ? $0 : nil
        }
        let remaining = usage?.lastTokenUsage?.totalTokens.flatMap(AgentTokenUsage.count)
          .flatMap { used in capacity.map { max(0, $0 - used) } }
        snapshot = AgentSessionUsage(
          model: model, modelID: nil, effort: nil, sampledAt: date, tokens: counts,
          contextCapacity: capacity, contextRemaining: remaining, contextRemainingPercent: nil,
          windows: windows)
      }
    }
    return snapshot
  }

  static func claude(_ url: URL) -> AgentSessionUsage? {
    guard let data = tail(url) else { return nil }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let dates = ISO8601DateFormatter()
    for line in data.split(separator: 0x0A).reversed() {
      guard mentions(line, ["\"usage\""]),
        let event = try? decoder.decode(ClaudeEvent.self, from: Data(line)),
        event.type == "assistant", let message = event.message, let usage = message.usage,
        let model = AgentUsageText.modelName(message.model),
        let date = AgentUsageText.timestamp(event.timestamp, using: dates)
      else { continue }
      let input = AgentTokenUsage.sum(
        usage.inputTokens, usage.cacheReadInputTokens, usage.cacheCreationInputTokens)
      let counts = AgentTokenUsage(
        label: "Last response", input: input, output: usage.outputTokens,
        cached: usage.cacheReadInputTokens, total: AgentTokenUsage.sum(input, usage.outputTokens))
      guard counts != nil else { continue }
      return AgentSessionUsage(
        model: model, modelID: AgentUsageText.clean(message.model), effort: nil,
        sampledAt: date, tokens: counts, contextCapacity: nil, contextRemaining: nil,
        contextRemainingPercent: nil, windows: [])
    }
    return nil
  }

  static func history(
    paths: AgentUsagePaths, provider: AgentProvider, now: Date = .now, calendar: Calendar = .current
  ) -> [AgentUsageDay] {
    let today = calendar.startOfDay(for: now)
    let days = (0...6).reversed().compactMap {
      calendar.date(byAdding: .day, value: -$0, to: today)
    }
    guard let start = days.first else { return [] }
    let directory =
      provider == .codex
      ? paths.codexHome.appendingPathComponent("sessions")
      : paths.claudeHome.appendingPathComponent("projects")
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let dates = ISO8601DateFormatter()
    var totals: [Date: Int] = [:]
    var claudeResponses: [String: (date: Date, tokens: Int)] = [:]
    var seenFiles = Set<String>()

    for url in recent(in: directory, limit: 20, since: start) {
      guard seenFiles.insert(url.lastPathComponent).inserted,
        let data = tail(url, limit: 1_048_576)
      else { continue }
      var priorTotal: Int?
      for line in data.split(separator: 0x0A) {
        switch provider {
        case .codex:
          guard mentions(line, ["\"token_count\""]),
            let event = try? decoder.decode(CodexEvent.self, from: Data(line)),
            event.type == "event_msg", event.payload.type == "token_count",
            let info = event.payload.info,
            let total = AgentTokenUsage.count(info.totalTokenUsage?.totalTokens),
            let timestamp = AgentUsageText.timestamp(event.timestamp, using: dates)
          else { continue }
          let tokens =
            priorTotal.map { total >= $0 ? total - $0 : 0 }
            ?? AgentTokenUsage.count(info.lastTokenUsage?.totalTokens) ?? 0
          priorTotal = max(total, priorTotal ?? 0)
          if (start...now).contains(timestamp), tokens > 0 {
            totals[calendar.startOfDay(for: timestamp), default: 0] += tokens
          }
        case .claude:
          guard mentions(line, ["\"usage\""]),
            let event = try? decoder.decode(ClaudeEvent.self, from: Data(line)),
            event.type == "assistant", let message = event.message, let usage = message.usage,
            AgentUsageText.modelName(message.model) != nil,
            let timestamp = AgentUsageText.timestamp(event.timestamp, using: dates),
            (start...now).contains(timestamp),
            let tokens = AgentTokenUsage.sum(
              usage.inputTokens, usage.cacheReadInputTokens, usage.cacheCreationInputTokens,
              usage.outputTokens), tokens > 0,
            let id = message.id ?? event.uuid
          else { continue }
          if tokens > (claudeResponses[id]?.tokens ?? 0) {
            claudeResponses[id] = (calendar.startOfDay(for: timestamp), tokens)
          }
        }
      }
    }
    for response in claudeResponses.values {
      totals[response.date, default: 0] += response.tokens
    }
    return days.map { AgentUsageDay(date: $0, tokens: totals[$0]) }
  }

  private static func tail(_ url: URL, limit: Int = tailBytes) -> Data? {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? handle.close() }
    do {
      let size = try handle.seekToEnd()
      let start = size > limit ? size - UInt64(limit) : 0
      try handle.seek(toOffset: start)
      var bytes = try handle.read(upToCount: limit) ?? Data()
      if start > 0, let firstLine = bytes.firstIndex(of: 0x0A) {
        bytes.removeSubrange(...firstLine)
      }
      return bytes
    } catch {
      return nil
    }
  }

  private static func mentions(_ bytes: Data.SubSequence, _ fields: [String]) -> Bool {
    fields.contains { bytes.range(of: Data($0.utf8)) != nil }
  }

  static func claudeDesktopPlanUsage(_ url: URL, now: Date = .now) -> AgentSessionUsage? {
    guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
      values.isRegularFile == true, let size = values.fileSize, (2...1_048_576).contains(size),
      let data = try? Data(contentsOf: url),
      let history = try? JSONDecoder().decode(ClaudeDesktopHistory.self, from: data)
    else { return nil }
    let maxAge: TimeInterval = 6 * 3_600
    for sample in history.samples.reversed() {
      let timestamp = Date(timeIntervalSince1970: sample.t / 1_000)
      guard timestamp <= now.addingTimeInterval(60), now.timeIntervalSince(timestamp) <= maxAge
      else { continue }
      let windows: [AgentRateWindow] = [
        ("claude-5h", "5-hour", sample.u["fh"]),
        ("claude-week", "Weekly", sample.u["sd"]),
      ].compactMap { id, label, value in
        AgentRateWindow(id: id, label: label, usedPercent: value, resetsAt: nil)
      }
      if !windows.isEmpty {
        return AgentSessionUsage(
          model: nil, modelID: nil, effort: nil, sampledAt: timestamp, tokens: nil,
          contextCapacity: nil, contextRemaining: nil, contextRemainingPercent: nil,
          windows: windows)
      }
    }
    return nil
  }
}

private struct ClaudeDesktopHistory: Decodable {
  let samples: [Sample]

  struct Sample: Decodable {
    let t: Double
    let u: [String: Double]
  }
}

private struct CodexEvent: Decodable {
  let type: String
  let timestamp: String
  let payload: Payload

  struct Payload: Decodable {
    let type: String?
    let model: String?
    let info: Info?
    let rateLimits: CodexLimitBucket?

    struct Info: Decodable {
      let modelContextWindow: Int?
      let totalTokenUsage: Counts?
      let lastTokenUsage: Counts?
    }
  }

  struct Counts: Decodable {
    let inputTokens: Int?
    let outputTokens: Int?
    let cachedInputTokens: Int?
    let reasoningOutputTokens: Int?
    let totalTokens: Int?

    func summary(label: String) -> AgentTokenUsage? {
      AgentTokenUsage(
        label: label, input: inputTokens, output: outputTokens,
        cached: cachedInputTokens, reasoning: reasoningOutputTokens, total: totalTokens)
    }
  }
}

private struct ClaudeEvent: Decodable {
  let uuid: String?
  let type: String
  let timestamp: String
  let message: Message?

  struct Message: Decodable {
    let id: String?
    let model: String?
    let usage: Usage?
  }

  struct Usage: Decodable {
    let inputTokens: Int?
    let outputTokens: Int?
    let cacheReadInputTokens: Int?
    let cacheCreationInputTokens: Int?
  }
}
