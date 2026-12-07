import Foundation

struct ClaudeUsageBridge: Sendable {
  static let argument = "--claude-usage-statusline"
  static let updatedNotification = Notification.Name("local.arclet.workspace.claudeUsageUpdated")
  private static let maximumBytes = 1_048_576
  private static let wrapPrefix = "tee >("
  private static let wrapSuffix = " >/dev/null) | "

  enum State: Equatable, Sendable {
    case unavailable
    case ready
    case connected
    case custom
  }

  enum ConfigurationError: LocalizedError {
    case unavailable
    case custom
    case changed

    var errorDescription: String? {
      switch self {
      case .unavailable: "Arclet could not edit the Claude Code settings file."
      case .custom: "Claude Code already has a status line. Its command was preserved."
      case .changed: "Claude Code settings changed during setup. Try again."
      }
    }
  }

  let paths: AgentUsagePaths
  let executable: URL?

  private var settingsURL: URL { paths.claudeHome.appendingPathComponent("settings.json") }

  var command: String? {
    executable.map { url in
      let path = url.path.replacingOccurrences(of: "'", with: "'\\''")
      return "'\(path)' \(Self.argument)"
    }
  }

  var pipeline: String? { command.map { "tee >(\($0) >/dev/null)" } }

  var isInstalled: Bool {
    let manager = FileManager.default
    if manager.fileExists(atPath: paths.claudeHome.path) { return true }
    let homeCLI = manager.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/claude")
    let localCLI = paths.claudeHome.appendingPathComponent("local/claude")
    return [
      "/opt/homebrew/bin/claude",
      "/usr/local/bin/claude",
      homeCLI.path,
      localCLI.path,
    ].contains { manager.isExecutableFile(atPath: $0) }
  }

  func state() -> State {
    guard let command, isInstalled,
      let config = try? configuration()
    else { return .unavailable }
    guard let raw = config.values["statusLine"] else { return .ready }
    guard let currentCommand = (raw as? [String: Any])?["command"] as? String else {
      return .custom
    }
    if currentCommand == command || isWrappedCommand(currentCommand, matching: command) {
      return .connected
    }
    if currentCommand.contains(Self.argument) { return .ready }
    return .custom
  }

  func setEnabled(_ enabled: Bool, wrapCustom: Bool = false) throws {
    guard let command, isInstalled else {
      throw ConfigurationError.unavailable
    }
    try FileManager.default.createDirectory(
      at: paths.claudeHome, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    var config = try configuration()
    let existing = config.values["statusLine"]
    let existingCommand = (existing as? [String: Any])?["command"] as? String
    if enabled {
      if existing != nil {
        if let existingCommand,
          existingCommand == command || isWrappedCommand(existingCommand, matching: command)
        {
          return
        }
        if let existingCommand, existingCommand.contains(Self.argument) {
          config.values["statusLine"] = ["type": "command", "command": command]
        } else if wrapCustom, let existingCommand, !existingCommand.isEmpty {
          config.values["statusLine"] = [
            "type": "command",
            "command": Self.wrapPrefix + command + Self.wrapSuffix + existingCommand,
          ]
        } else {
          throw ConfigurationError.custom
        }
      } else {
        config.values["statusLine"] = ["type": "command", "command": command]
      }
    } else if existing != nil {
      if let unwrapped = existingCommand.flatMap({ unwrappedCommand($0, matching: command) }) {
        config.values["statusLine"] = ["type": "command", "command": unwrapped]
      } else if existingCommand == command
        || existingCommand?.contains(Self.argument) == true
      {
        config.values.removeValue(forKey: "statusLine")
      } else {
        throw ConfigurationError.custom
      }
    }
    let current = try configuration()
    guard current.raw == config.raw else { throw ConfigurationError.changed }
    let data = try JSONSerialization.data(
      withJSONObject: config.values,
      options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    var document = data
    document.append(0x0A)
    let resolvedSettings = settingsURL.resolvingSymlinksInPath()
    try document.write(to: resolvedSettings, options: .atomic)
    if let permissions = current.permissions {
      try FileManager.default.setAttributes(
        [.posixPermissions: permissions], ofItemAtPath: resolvedSettings.path)
    }
  }

  private func isWrappedCommand(_ value: String, matching command: String) -> Bool {
    value.hasPrefix(Self.wrapPrefix + command + Self.wrapSuffix)
  }

  private func unwrappedCommand(_ value: String, matching command: String) -> String? {
    let prefix = Self.wrapPrefix + command + Self.wrapSuffix
    guard value.hasPrefix(prefix) else { return nil }
    let remainder = String(value.dropFirst(prefix.count))
    return remainder.isEmpty ? nil : remainder
  }

  func snapshot() -> AgentSessionUsage? {
    guard let bytes = Self.read(paths.claudeSnapshot, maxBytes: Self.maximumBytes)
    else { return nil }
    return try? JSONDecoder().decode(AgentSessionUsage.self, from: bytes)
  }

  static func receive(
    _ input: Data, paths: AgentUsagePaths, sampledAt: Date = .now
  ) throws -> AgentSessionUsage {
    let snapshot = try parse(input, sampledAt: sampledAt)
    let directory = paths.claudeSnapshot.deletingLastPathComponent()
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(snapshot).write(to: paths.claudeSnapshot, options: .atomic)
    return snapshot
  }

  static func runFromStandardInput() {
    do {
      var input = Data()
      while input.count <= maximumBytes {
        let count = min(65_536, maximumBytes + 1 - input.count)
        guard let chunk = try FileHandle.standardInput.read(upToCount: count), !chunk.isEmpty else {
          break
        }
        input.append(chunk)
      }
      let snapshot = try receive(input, paths: AgentUsagePaths())
      DistributedNotificationCenter.default().postNotificationName(
        updatedNotification, object: nil, userInfo: nil, deliverImmediately: true)
      let parts = [
        snapshot.model,
        snapshot.contextRemainingPercent.map { "\(Int($0))% context left" },
      ].compactMap { $0 }
      if !parts.isEmpty { print(parts.joined(separator: " · ")) }
    } catch {
      return
    }
  }

  static func parse(_ input: Data, sampledAt: Date) throws -> AgentSessionUsage {
    guard input.count <= maximumBytes else { throw CocoaError(.fileReadTooLarge) }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let payload = try decoder.decode(StatusInput.self, from: input)
    let context = payload.contextWindow
    let usage = context?.currentUsage
    let inputTokens =
      AgentTokenUsage.count(context?.totalInputTokens)
      ?? AgentTokenUsage.sum(
        usage?.inputTokens, usage?.cacheReadInputTokens, usage?.cacheCreationInputTokens)
    let outputTokens = context?.totalOutputTokens ?? usage?.outputTokens
    let tokens = AgentTokenUsage(
      label: "Last response", input: inputTokens, output: outputTokens,
      cached: usage?.cacheReadInputTokens, total: AgentTokenUsage.sum(inputTokens, outputTokens))
    let capacity = AgentTokenUsage.count(context?.contextWindowSize).flatMap { $0 > 0 ? $0 : nil }
    let rawPercent =
      context?.remainingPercentage
      ?? context?.usedPercentage.map { 100 - $0 }
    let percent = rawPercent.flatMap { (0...100).contains($0) ? $0 : nil }
    let currentContextTokens = AgentTokenUsage.sum(
      usage?.inputTokens, usage?.cacheReadInputTokens, usage?.cacheCreationInputTokens)
    let remaining: Int?
    if let capacity, let percent {
      remaining = min(capacity, max(0, Int((Double(capacity) * percent / 100).rounded())))
    } else if let capacity, let currentContextTokens {
      remaining = max(0, capacity - currentContextTokens)
    } else if let capacity, let inputTokens {
      remaining = max(0, capacity - inputTokens)
    } else {
      remaining = nil
    }
    let windows: [AgentRateWindow] = [
      ("claude-5h", "5-hour", payload.rateLimits?.fiveHour),
      ("claude-week", "Weekly", payload.rateLimits?.sevenDay),
      ("claude-spend", "Spend limit", payload.rateLimits?.spendLimit),
    ].compactMap { id, label, reported in
      AgentRateWindow(
        id: id, label: label, usedPercent: reported?.usedPercentage, resetsAt: reported?.resetsAt)
    }
    let modelID = AgentUsageText.clean(payload.model?.id)
    return AgentSessionUsage(
      model: AgentUsageText.clean(payload.model?.displayName) ?? AgentUsageText.modelName(modelID),
      modelID: modelID, effort: AgentUsageText.clean(payload.effort?.level), sampledAt: sampledAt,
      tokens: tokens, contextCapacity: capacity, contextRemaining: remaining,
      contextRemainingPercent: percent, windows: windows)
  }

  private func configuration() throws -> (raw: Data?, values: [String: Any], permissions: Int?) {
    let resolved = settingsURL.resolvingSymlinksInPath()
    let manager = FileManager.default
    if !manager.fileExists(atPath: resolved.path) { return (nil, [:], nil) }
    guard let attributes = try? manager.attributesOfItem(atPath: resolved.path),
      attributes[.type] as? FileAttributeType == .typeRegular
    else { throw ConfigurationError.unavailable }
    guard let bytes = Self.read(resolved, maxBytes: Self.maximumBytes) else {
      guard let sizeValues = try? resolved.resourceValues(forKeys: [.fileSizeKey]),
        sizeValues.fileSize == 0
      else { throw ConfigurationError.unavailable }
      return (Data(), [:], attributes[.posixPermissions] as? Int)
    }
    let text = String(decoding: bytes, as: UTF8.self).trimmingCharacters(
      in: .whitespacesAndNewlines)
    if text.isEmpty {
      return (bytes, [:], attributes[.posixPermissions] as? Int)
    }
    guard let values = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else {
      throw ConfigurationError.unavailable
    }
    return (bytes, values, attributes[.posixPermissions] as? Int)
  }

  private static func read(_ url: URL, maxBytes: Int) -> Data? {
    guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
      values.isRegularFile == true, let size = values.fileSize, (1...maxBytes).contains(size),
      let handle = try? FileHandle(forReadingFrom: url)
    else { return nil }
    defer { try? handle.close() }
    guard let data = try? handle.read(upToCount: maxBytes + 1), data.count <= maxBytes else {
      return nil
    }
    return data
  }
}

private struct StatusInput: Decodable {
  let model: Model?
  let contextWindow: Context?
  let rateLimits: Limits?
  let effort: Effort?

  struct Model: Decodable {
    let id: String?
    let displayName: String?
  }

  struct Context: Decodable {
    let totalInputTokens: Int?
    let totalOutputTokens: Int?
    let contextWindowSize: Int?
    let usedPercentage: Double?
    let remainingPercentage: Double?
    let currentUsage: Usage?

    struct Usage: Decodable {
      let inputTokens: Int?
      let outputTokens: Int?
      let cacheCreationInputTokens: Int?
      let cacheReadInputTokens: Int?
    }
  }

  struct Limits: Decodable {
    let fiveHour: Window?
    let sevenDay: Window?
    let spendLimit: Window?

    struct Window: Decodable {
      let usedPercentage: Double?
      let resetsAt: Double?
    }
  }

  struct Effort: Decodable {
    let level: String?

    init(from decoder: any Decoder) throws {
      if let container = try? decoder.singleValueContainer(),
        let scalar = try? container.decode(String.self)
      {
        level = scalar
        return
      }
      let container = try decoder.container(keyedBy: CodingKeys.self)
      level = try container.decodeIfPresent(String.self, forKey: .level)
    }

    private enum CodingKeys: String, CodingKey {
      case level
    }
  }
}
