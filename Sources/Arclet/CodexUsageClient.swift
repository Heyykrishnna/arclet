import Darwin
import Foundation

struct CodexUsageClient: Sendable {
  let executable: URL
  private static let timeout: Duration = .seconds(9)
  private static let maximumResponse = 2_097_152

  static func installed() -> CodexUsageClient? {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let candidates = [
      "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
      "/Applications/Codex.app/Contents/Resources/codex",
      "/opt/homebrew/bin/codex",
      "/usr/local/bin/codex",
      "\(home)/.local/bin/codex",
      "\(home)/.volta/bin/codex",
    ]
    return candidates.first(where: FileManager.default.isExecutableFile(atPath:))
      .map { CodexUsageClient(executable: URL(fileURLWithPath: $0)) }
  }

  func fetch() -> CodexAccountUsage? {
    let task = Process()
    let input = Pipe()
    let output = Pipe()
    task.executableURL = executable
    task.arguments = ["app-server", "--listen", "stdio://"]
    task.currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
    task.standardInput = input
    task.standardOutput = output
    task.standardError = FileHandle.nullDevice

    let writer = input.fileHandleForWriting
    let reader = output.fileHandleForReading
    _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
    do { try task.run() } catch { return nil }
    defer {
      try? writer.close()
      if task.isRunning { task.terminate() }
      try? reader.close()
    }
    let initialize = """
      {"id":1,"method":"initialize","params":{"clientInfo":{"name":"arclet","version":"1.7.0"}}}
      """
    guard (try? writer.write(contentsOf: Data((initialize + "\n").utf8))) != nil else { return nil }

    let end = ContinuousClock.now.advanced(by: Self.timeout)
    var source = Data()
    var waiting: Set<Int> = [2, 3]
    var limits: RateResult?
    var usage: TokenResult?
    var initialized = false
    let decoder = JSONDecoder()
    while !waiting.isEmpty, ContinuousClock.now < end, source.count < Self.maximumResponse {
      var descriptor = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
      let ready = poll(&descriptor, 1, 150)
      if ready < 0 { break }
      if ready == 0 { continue }
      if descriptor.revents & Int16(POLLIN) == 0 { break }

      var bytes = [UInt8](repeating: 0, count: 8192)
      let count = bytes.withUnsafeMutableBytes {
        Darwin.read(reader.fileDescriptor, $0.baseAddress, $0.count)
      }
      guard count > 0 else { break }
      source.append(contentsOf: bytes.prefix(count))
      while let newline = source.firstIndex(of: 0x0A) {
        let line = Data(source[..<newline])
        source.removeSubrange(...newline)
        guard let response = try? decoder.decode(ResponseID.self, from: line),
          let id = response.id
        else { continue }
        if id == 1, !initialized {
          if response.error != nil { return nil }
          initialized = true
          let reads = """
            {"method":"initialized"}
            {"id":2,"method":"account/rateLimits/read"}
            {"id":3,"method":"account/usage/read"}

            """
          guard (try? writer.write(contentsOf: Data(reads.utf8))) != nil else { return nil }
        } else if waiting.remove(id) != nil {
          if id == 2 { limits = try? decoder.decode(RateEnvelope.self, from: line).result }
          if id == 3 { usage = try? decoder.decode(TokenEnvelope.self, from: line).result }
        }
      }
    }

    guard limits != nil || usage != nil else { return nil }
    return Self.account(limits: limits, usage: usage, sampledAt: .now)
  }

  private static func account(
    limits: RateResult?, usage: TokenResult?, sampledAt: Date
  ) -> CodexAccountUsage {
    let primary = limits?.rateLimits
    let buckets = limits?.rateLimitsByLimitId ?? [:]
    let all = buckets.keys.sorted { first, second in
      if first == "codex" { return second != "codex" }
      if second == "codex" { return false }
      return first < second
    }.flatMap { buckets[$0]?.windows(fallbackID: $0, includeBucket: true) ?? [] }
    let windows = all.isEmpty ? primary?.windows() : all
    let today = sampledAt.formatted(.iso8601.year().month().day().dateSeparator(.dash))
    return CodexAccountUsage(
      sampledAt: sampledAt, windows: windows,
      plan: AgentUsageText.clean(primary?.planType ?? buckets["codex"]?.planType),
      todayTokens: AgentTokenUsage.count(
        usage?.dailyUsageBuckets?.first { $0.startDate == today }?.tokens),
      lifetimeTokens: AgentTokenUsage.count(usage?.summary?.lifetimeTokens),
      resetCredits: AgentTokenUsage.count(limits?.rateLimitResetCredits?.availableCount))
  }
}

private struct ResponseID: Decodable {
  let id: Int?
  let error: RPCError?

  struct RPCError: Decodable {
    let code: Int
  }
}

private struct RateEnvelope: Decodable {
  let result: RateResult?
}

private struct RateResult: Decodable {
  let rateLimits: CodexLimitBucket?
  let rateLimitsByLimitId: [String: CodexLimitBucket]?
  let rateLimitResetCredits: ResetCredits?

  struct ResetCredits: Decodable { let availableCount: Int? }
}

private struct TokenEnvelope: Decodable {
  let result: TokenResult?
}

private struct TokenResult: Decodable {
  let summary: Summary?
  let dailyUsageBuckets: [Day]?

  struct Summary: Decodable { let lifetimeTokens: Int? }
  struct Day: Decodable {
    let startDate: String?
    let tokens: Int?
  }
}
