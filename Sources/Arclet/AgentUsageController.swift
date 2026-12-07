import Foundation
import Observation

@MainActor
@Observable
final class AgentUsageController {
  private let paths = AgentUsagePaths()
  private let executable = Bundle.main.executableURL
  private let claudeWebClient: ClaudeWebClient
  private var lastAccountAttempt: Date?
  private var lastClaudeAttempt: Date?
  private var readingLocal = false

  private(set) var readingAccount = false
  private(set) var readingClaudeAccount = false
  private(set) var connectingClaude = false
  private(set) var configuringClaude = false
  private(set) var codex: AgentSessionUsage?
  private(set) var claude: AgentSessionUsage?
  private(set) var account: CodexAccountUsage?
  private(set) var claudeAccount: ClaudeAccountUsage?
  private(set) var claudeConnected: Bool
  private(set) var localLoaded = false
  private(set) var accountUnavailable = false
  private(set) var claudeAccountError: String?
  private(set) var claudeState: ClaudeUsageBridge.State = .unavailable
  private(set) var claudeError: String?
  private var bridgeObserver: NSObjectProtocol?

  init(defaults: UserDefaults = .standard) {
    let webClient = ClaudeWebClient(defaults: defaults)
    claudeWebClient = webClient
    claudeConnected = webClient.isMarkedConnected
    bridgeObserver = DistributedNotificationCenter.default().addObserver(
      forName: ClaudeUsageBridge.updatedNotification, object: nil, queue: .main
    ) { [weak self] _ in
      Task { @MainActor [weak self] in
        guard let self else { return }
        await self.refreshLocal()
      }
    }
  }

  var bridgePipeline: String? {
    ClaudeUsageBridge(paths: paths, executable: executable).pipeline
  }

  func refreshLocal() async {
    guard !readingLocal else { return }
    readingLocal = true
    defer { readingLocal = false }
    let paths = paths
    let executable = executable
    let data = await Task.detached(priority: .utility) {
      AgentLocalUsage.read(paths: paths, executable: executable)
    }.value
    codex = data.codex
    claude = data.claude
    claudeState = data.claudeBridge
    localLoaded = true
  }

  func refreshAccount(force: Bool = false) async {
    async let codexTask: Void = refreshCodexAccount(force: force)
    async let claudeTask: Void = refreshClaudeAccount(force: force)
    _ = await (codexTask, claudeTask)
  }

  func refreshCodexAccount(force: Bool = false) async {
    guard !readingAccount,
      force || lastAccountAttempt.map({ Date().timeIntervalSince($0) >= 60 }) != false
    else { return }
    lastAccountAttempt = .now
    readingAccount = true
    defer { readingAccount = false }
    let fresh = await Task.detached(priority: .utility) {
      CodexUsageClient.installed()?.fetch()
    }.value
    if let fresh { account = fresh }
    accountUnavailable = fresh == nil
  }

  func refreshClaudeAccount(force: Bool = false) async {
    guard !readingClaudeAccount else { return }
    let hasSession = await claudeWebClient.hasSession()
    claudeConnected = hasSession
    guard hasSession else {
      claudeAccount = nil
      return
    }
    guard force || lastClaudeAttempt.map({ Date().timeIntervalSince($0) >= 60 }) != false else {
      return
    }
    lastClaudeAttempt = .now
    readingClaudeAccount = true
    defer { readingClaudeAccount = false }
    let result = await claudeWebClient.fetchUsage()
    applyClaudeSyncResult(result, fromConnect: false)
  }

  func connectClaudeAccount() async {
    guard !connectingClaude else { return }
    connectingClaude = true
    claudeAccountError = nil
    defer { connectingClaude = false }
    let result = await claudeWebClient.connect()
    applyClaudeSyncResult(result, fromConnect: true)
  }

  func disconnectClaudeAccount() async {
    await claudeWebClient.disconnect()
    claudeAccount = nil
    claudeConnected = false
    claudeAccountError = nil
    lastClaudeAttempt = nil
  }

  func configureClaude(enabled: Bool, wrapCustom: Bool = false) async {
    guard !configuringClaude else { return }
    configuringClaude = true
    defer { configuringClaude = false }
    claudeError = nil
    let bridge = ClaudeUsageBridge(paths: paths, executable: executable)
    do {
      try await Task.detached(priority: .userInitiated) {
        try bridge.setEnabled(enabled, wrapCustom: wrapCustom)
      }.value
      claudeState = bridge.state()
      await refreshLocal()
    } catch {
      claudeState = bridge.state()
      claudeError =
        (error as? ClaudeUsageBridge.ConfigurationError)?.errorDescription
        ?? "Arclet could not save the Claude status line."
    }
  }

  private func applyClaudeSyncResult(_ result: ClaudeWebClient.SyncResult, fromConnect: Bool) {
    switch result {
    case .connected(let usage):
      claudeAccount = usage
      claudeConnected = true
      claudeAccountError = nil
      lastClaudeAttempt = .now
    case .unauthorized:
      claudeAccount = nil
      claudeConnected = false
      claudeAccountError =
        fromConnect
        ? "Sign-in did not complete."
        : "Your Claude session expired. Connect Claude again to sync usage."
    case .unavailable:
      if claudeAccount == nil {
        claudeAccountError =
          "Could not sync Claude usage right now. Try refreshing in a moment."
      }
    case .cancelled:
      break
    }
  }
}
