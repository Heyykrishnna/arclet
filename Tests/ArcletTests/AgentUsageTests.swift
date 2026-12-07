import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Arclet

@Test
func contextMeterUsesContextMeasurementsInsteadOfSessionTotals() throws {
  let date = Date(timeIntervalSince1970: 100)
  let usage = AgentSessionUsage(
    model: "Model", modelID: nil, effort: nil, sampledAt: date,
    tokens: AgentTokenUsage(label: "Session tokens", input: 90_000, output: 20_000),
    contextCapacity: 200_000, contextRemaining: 150_000, contextRemainingPercent: 65,
    windows: [])
  let context = try #require(AgentContextUsage(session: usage))
  #expect(context.remaining == 150_000 && context.used == 50_000)
  #expect(context.remainingFraction == 0.75 && context.usedFraction == 0.25)

  let percentOnly = AgentSessionUsage(
    model: "Model", modelID: nil, effort: nil, sampledAt: date, tokens: nil,
    contextCapacity: 200_000, contextRemaining: nil, contextRemainingPercent: 12.5, windows: [])
  let partial = try #require(AgentContextUsage(session: percentOnly))
  #expect(partial.remainingFraction == 0.125)
  #expect(partial.used == nil && partial.remaining == nil)

  let missing = AgentSessionUsage(
    model: "Model", modelID: nil, effort: nil, sampledAt: date, tokens: usage.tokens,
    contextCapacity: 200_000, contextRemaining: nil, contextRemainingPercent: nil, windows: [])
  #expect(AgentContextUsage(session: missing) == nil)
}

@Test @MainActor
func rateWindowMeterRendersDifferentDisplaysAtBothPanelDensities() throws {
  let suite = "arclet-window-render-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let now = Date(timeIntervalSince1970: 1_791_000_000)
  let windows = [
    try #require(
      AgentRateWindow(
        id: "5h", label: "5-hour", usedPercent: 38, resetsAt: now.timeIntervalSince1970 + 7_200)),
    try #require(
      AgentRateWindow(
        id: "weekly", label: "Weekly", usedPercent: 62.5,
        resetsAt: now.timeIntervalSince1970 + 86_400)
    ),
    try #require(
      AgentRateWindow(
        id: "elapsed", label: "5-hour", usedPercent: 15, resetsAt: now.timeIntervalSince1970 - 30)
    ),
  ]

  for density in PanelDensity.allCases {
    var images: [Data] = []
    for style in ["bar", "dots"] {
      defaults.set(style, forKey: "agentContextDisplay")
      let view = VStack(alignment: .leading, spacing: 9) {
        ForEach(windows) { window in
          AgentRateWindowMeter(window: window, now: now, tint: .blue)
        }
      }
      .frame(width: (density.width - 57) / 2 - 22)
      .padding(11)
      .background(.white)
      .environment(\.colorScheme, .light)
      .defaultAppStorage(defaults)
      let image = try #require(ImageRenderer(content: view).cgImage)
      let data = try #require(
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
      images.append(data)
      if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
        let url = URL(fileURLWithPath: directory).appendingPathComponent(
          "\(density.rawValue)-Window-\(style).png")
        try data.write(to: url)
      }
    }
    #expect(images.first != images.last)
  }
}

@Test
func codexUsageReadsTheLatestModelTokensAndWindowsFromLocalEvents() throws {
  let folder = try agentFixtureFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let file = folder.appendingPathComponent("rollout.jsonl")
  let text = """
    {"timestamp":"2026-10-01T10:00:00.000Z","type":"turn_context","payload":{"model":"gpt-6.2-sol","ignored":"private prompt"}}
    invalid-line
    {"timestamp":"2026-10-01T10:10:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"model_context_window":200000,"total_token_usage":{"input_tokens":80000,"output_tokens":500,"cached_input_tokens":20000,"total_tokens":80500},"last_token_usage":{"total_tokens":30000}},"rate_limits":{"limit_id":"codex","primary":{"used_percent":27,"window_minutes":300,"resets_at":1790856000},"secondary":{"used_percent":84.5,"window_minutes":10080,"resets_at":1791040000}}}}
    """
  try Data(text.utf8).write(to: file)
  let usage = try #require(AgentUsageLogs.codex(file))
  #expect(usage.model == "GPT-6.2-sol")
  #expect(usage.tokens?.total == 80_500)
  #expect(usage.tokens?.cached == 20_000)
  #expect(usage.contextRemaining == 170_000)
  #expect(usage.windows.map(\.label) == ["5-hour", "Weekly"])
  #expect(usage.windows.map(\.remaining) == [73, 15.5])
  #expect(usage.windows[0].elapsed(at: Date(timeIntervalSince1970: 1_790_856_001)))
}

@Test
func claudeLocalUsageCountsCacheTokensAndIgnoresSyntheticResponses() throws {
  let folder = try agentFixtureFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let file = folder.appendingPathComponent("session.jsonl")
  let text = """
    {"type":"assistant","timestamp":"2026-10-01T10:00:00Z","message":{"model":"claude-opus-5-5","content":[{"text":"private response"}],"usage":{"input_tokens":20,"cache_read_input_tokens":200,"cache_creation_input_tokens":40,"output_tokens":10}}}
    {"type":"assistant","timestamp":"2026-10-01T10:10:00Z","message":{"model":"<synthetic>","usage":{"input_tokens":0,"output_tokens":0}}}
    """
  try Data(text.utf8).write(to: file)
  let usage = try #require(AgentUsageLogs.claude(file))
  #expect(usage.model == "Claude Opus 5.5")
  #expect(usage.modelID == "claude-opus-5-5")
  #expect(usage.tokens?.input == 260)
  #expect(usage.tokens?.total == 270)
  #expect(usage.windows.isEmpty)
}

@Test
func claudeStatusLinePersistsOnlyItsUsageSnapshot() throws {
  let folder = try agentFixtureFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let paths = AgentUsagePaths(home: folder, environment: [:], support: folder)
  let sample = Date(timeIntervalSince1970: 1_791_000_000)
  let body = """
    {"workspace":{"current_dir":"/private-example-directory"},"session_id":"private-example-session","model":{"display_name":"Opus","id":"claude-opus-5-5"},"effort":{"level":"high"},"context_window":{"total_input_tokens":16000,"total_output_tokens":1100,"context_window_size":200000,"remaining_percentage":92,"current_usage":{"cache_read_input_tokens":4000}},"rate_limits":{"five_hour":{"used_percentage":24.5,"resets_at":1791007200},"seven_day":{"used_percentage":65,"resets_at":1791100000}}}
    """
  let usage = try ClaudeUsageBridge.receive(Data(body.utf8), paths: paths, sampledAt: sample)
  let bridge = ClaudeUsageBridge(paths: paths, executable: nil)
  #expect(bridge.snapshot() == usage)
  #expect(usage.model == "Opus")
  #expect(usage.modelID == "claude-opus-5-5")
  #expect(usage.contextRemaining == 184_000)
  #expect(usage.tokens?.output == 1100)
  #expect(usage.windows.map(\.remaining) == [75.5, 35])
  let stored = try String(contentsOf: paths.claudeSnapshot, encoding: .utf8)
  #expect(!stored.contains("private-example"))
}

@Test
func claudeSetupPreservesCustomStatusLinesAndOtherPreferences() throws {
  let folder = try agentFixtureFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let paths = AgentUsagePaths(home: folder, environment: [:], support: folder)
  try FileManager.default.createDirectory(at: paths.claudeHome, withIntermediateDirectories: true)
  let file = paths.claudeHome.appendingPathComponent("settings.json")
  let original = Data(#"{"theme":"dark"}"#.utf8)
  try original.write(to: file)
  let executable = folder.appendingPathComponent("Arclet's app/Arclet")
  let bridge = ClaudeUsageBridge(paths: paths, executable: executable)
  #expect(bridge.state() == .ready)
  try bridge.setEnabled(true)
  #expect(bridge.state() == .connected)
  let connected = try String(contentsOf: file, encoding: .utf8)
  #expect(connected.contains("dark"))
  #expect(connected.contains(ClaudeUsageBridge.argument))
  try bridge.setEnabled(false)
  #expect(bridge.state() == .ready)

  let custom = Data(#"{"statusLine":{"type":"command","command":"my-claude-status"}}"#.utf8)
  try custom.write(to: file)
  #expect(bridge.state() == .custom)
  #expect(throws: ClaudeUsageBridge.ConfigurationError.custom) { try bridge.setEnabled(true) }
  #expect(try Data(contentsOf: file) == custom)
}

@Test
func codexClientReadsBothDocumentedRPCMethods() throws {
  let folder = try agentFixtureFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let executable = folder.appendingPathComponent("codex-fixture")
  let script = """
    #!/bin/sh
    IFS= read -r initialization || exit 1
    case "$initialization" in *initialize*) ;; *) exit 2 ;; esac
    printf '%s\\n' '{"id":1,"result":{}}'
    IFS= read -r notice || exit 3
    IFS= read -r limits || exit 4
    IFS= read -r usage || exit 5
    case "$limits" in *account/rateLimits/read*) ;; *) exit 6 ;; esac
    case "$usage" in *account/usage/read*) ;; *) exit 7 ;; esac
    printf '%s\\n' '{"id":3,"result":{"summary":{"lifetimeTokens":87000}}}'
    printf '%s\\n' '{"id":2,"result":{"rateLimits":{"limitId":"codex","planType":"plus"},"rateLimitsByLimitId":{"codex":{"limitId":"codex","primary":{"usedPercent":37,"windowDurationMins":300,"resetsAt":1791007200}},"extra":{"limitId":"extra","limitName":"Extra model","primary":{"usedPercent":75,"windowDurationMins":60}}},"rateLimitResetCredits":{"availableCount":2}}}'
    """
  try Data(script.utf8).write(to: executable)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
  let account = try #require(CodexUsageClient(executable: executable).fetch())
  #expect(account.plan == "plus")
  #expect(account.lifetimeTokens == 87_000)
  #expect(account.resetCredits == 2)
  #expect(account.windows?.map(\.label) == ["5-hour", "Extra model · 1-hour"])
  #expect(account.windows?.map(\.remaining) == [63, 25])
}

private func agentFixtureFolder() throws -> URL {
  let folder = FileManager.default.temporaryDirectory
    .appendingPathComponent("arclet-agent-\(UUID())", isDirectory: true)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  return folder
}

@Test
func claudeSetupWrapsCustomStatusLinesRewiresStalePathsAndUnwrapsCleanly() throws {
  let folder = try agentFixtureFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let paths = AgentUsagePaths(home: folder, environment: [:], support: folder)
  try FileManager.default.createDirectory(at: paths.claudeHome, withIntermediateDirectories: true)
  let file = paths.claudeHome.appendingPathComponent("settings.json")
  let executable = folder.appendingPathComponent("Applications/Arclet.app/Contents/MacOS/Arclet")
  let bridge = ClaudeUsageBridge(paths: paths, executable: executable)

  try Data().write(to: file)
  #expect(bridge.state() == .ready)

  let stale = Data(
    #"{"statusLine":{"type":"command","command":"'/old/dist/Arclet.app/Contents/MacOS/Arclet' --claude-usage-statusline"}}"#
      .utf8)
  try stale.write(to: file)
  #expect(bridge.state() == .ready)
  try bridge.setEnabled(true)
  #expect(bridge.state() == .connected)

  let custom = Data(#"{"statusLine":{"type":"command","command":"my-custom-status --json"}}"#.utf8)
  try custom.write(to: file)
  #expect(bridge.state() == .custom)
  try bridge.setEnabled(true, wrapCustom: true)
  #expect(bridge.state() == .connected)
  try bridge.setEnabled(false)
  #expect(bridge.state() == .custom)
  let saved = try #require(
    JSONSerialization.jsonObject(with: try Data(contentsOf: file)) as? [String: Any])
  let line = try #require(saved["statusLine"] as? [String: Any])
  #expect(line["command"] as? String == "my-custom-status --json")
}

@Test
func claudeStatusLineParsesMultiTurnCumulativeTokensUsedPercentageAndScalarEffort() throws {
  let sample = Date(timeIntervalSince1970: 1_791_000_500)
  let body = """
    {"model":{"display_name":"Opus","id":"claude-opus-4-8"},"effort":"high","context_window":{"total_input_tokens":1500000,"total_output_tokens":42000,"context_window_size":200000,"used_percentage":35,"current_usage":{"input_tokens":18000,"cache_read_input_tokens":52000}},"rate_limits":{"five_hour":{"used_percentage":18,"resets_at":1791007200}}}
    """
  let usage = try ClaudeUsageBridge.parse(Data(body.utf8), sampledAt: sample)
  #expect(usage.effort == "high")
  #expect(usage.contextRemainingPercent == 65)
  #expect(usage.contextRemaining == 130_000)
  let context = try #require(AgentContextUsage(session: usage))
  #expect(context.remainingFraction == 0.65)
}

@Test
func agentLocalUsagePrefersNewerSessionAndCarriesActiveWindows() throws {
  let now = Date(timeIntervalSince1970: 1_791_000_000)
  let activeWindow = try #require(
    AgentRateWindow(
      id: "claude-5h", label: "5-hour", usedPercent: 22, resetsAt: now.timeIntervalSince1970 + 900))
  let expiredWindow = try #require(
    AgentRateWindow(
      id: "claude-week", label: "Weekly", usedPercent: 80, resetsAt: now.timeIntervalSince1970 - 10)
  )
  let staleBridge = AgentSessionUsage(
    model: "Claude Opus 4.8", modelID: "claude-opus-4-8", effort: "medium",
    sampledAt: now.addingTimeInterval(-600), tokens: nil, contextCapacity: 200_000,
    contextRemaining: 100_000, contextRemainingPercent: 50,
    windows: [activeWindow, expiredWindow])
  let newerFallback = AgentSessionUsage(
    model: "Claude Sonnet 4.6", modelID: "claude-sonnet-4-6", effort: nil,
    sampledAt: now,
    tokens: AgentTokenUsage(label: "Last response", input: 1200, output: 300),
    contextCapacity: nil, contextRemaining: nil, contextRemainingPercent: nil, windows: [])
  let selected = try #require(
    AgentLocalUsage.selectClaudeUsage(bridge: staleBridge, fallback: newerFallback, now: now))
  #expect(selected.model == "Claude Sonnet 4.6")
  #expect(selected.windows == [activeWindow])
}

@Test
func claudeWebOrganizationAndUsageResponseParsingSelectsBestOrgAndParsesWindows() throws {
  let orgsJSON = """
    [
      {"uuid":"free-org","capabilities":["chat"],"billing_type":null,"rate_limit_tier":null},
      {"uuid":"max-org","capabilities":["chat","claude_max"],"billing_type":"stripe_subscription","rate_limit_tier":"default_claude_max_5x"}
    ]
    """
  let org = try #require(ClaudeAccountUsage.selectOrganization(from: Data(orgsJSON.utf8)))
  #expect(org.uuid == "max-org")
  #expect(org.plan == "Max")

  let usageJSON = """
    {
      "five_hour":{"utilization":28.5,"resets_at":"2026-12-08T01:00:00.000000+00:00"},
      "seven_day":{"utilization":61,"resets_at":"2026-12-12T10:00:00Z"}
    }
    """
  let sampledAt = Date(timeIntervalSince1970: 1_791_000_000)
  let parsed = try #require(
    ClaudeAccountUsage.parseUsage(Data(usageJSON.utf8), plan: org.plan, sampledAt: sampledAt))
  #expect(parsed.plan == "Max")
  #expect(parsed.windows.map(\.label) == ["5-hour", "Weekly"])
  #expect(parsed.windows.map(\.usedPercent) == [28.5, 61])
  #expect(parsed.windows[0].resetsAt != nil)
  #expect(parsed.windows[1].resetsAt != nil)
}

@Test
func claudeDesktopPlanUsageHistoryProvidesFallbackWindowsWhenRecent() throws {
  let folder = try agentFixtureFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let paths = AgentUsagePaths(home: folder, environment: [:], support: folder)
  let now = Date(timeIntervalSince1970: 1_796_662_200)
  try FileManager.default.createDirectory(
    at: paths.claudeDesktopUsage.deletingLastPathComponent(), withIntermediateDirectories: true)
  let history = """
    {"version":2,"samples":[
      {"t":1796661000000,"org":"a","u":{}},
      {"t":1796662100000,"org":"a","u":{"fh":34.5,"sd":52}}
    ]}
    """
  try Data(history.utf8).write(to: paths.claudeDesktopUsage)
  let session = try #require(
    AgentUsageLogs.claudeDesktopPlanUsage(paths.claudeDesktopUsage, now: now))
  #expect(session.windows.map(\.label) == ["5-hour", "Weekly"])
  #expect(session.windows.map(\.usedPercent) == [34.5, 52])
}

@Test
func resetCountdownClassificationUsesSeparateGreenYellowRedShadesForFiveHourAndWeekly() throws {
  let now = Date(timeIntervalSince1970: 1_796_000_000)

  func fiveHour(_ remaining: TimeInterval) throws -> ResetCountdownLevel {
    let window = try #require(
      AgentRateWindow(
        id: "claude-5h", label: "5-hour", usedPercent: 25,
        resetsAt: now.timeIntervalSince1970 + remaining))
    #expect(window.classification == .fiveHour)
    return try #require(window.resetLevel(at: now))
  }

  func weekly(_ remaining: TimeInterval) throws -> ResetCountdownLevel {
    let window = try #require(
      AgentRateWindow(
        id: "claude-week", label: "Weekly", usedPercent: 40,
        resetsAt: now.timeIntervalSince1970 + remaining))
    #expect(window.classification == .weekly)
    return try #require(window.resetLevel(at: now))
  }

  #expect(try fiveHour(4 * 3_600) == .freshGreen)
  #expect(try fiveHour(3 * 3_600) == .softGreen)
  #expect(try fiveHour(2 * 3_600) == .warmYellow)
  #expect(try fiveHour(60 * 60) == .amberYellow)
  #expect(try fiveHour(30 * 60) == .coralRed)
  #expect(try fiveHour(10 * 60) == .urgentRed)

  #expect(try weekly(6 * 86_400) == .freshGreen)
  #expect(try weekly(4 * 86_400) == .softGreen)
  #expect(try weekly((2 * 86_400) + (13 * 3_600)) == .warmYellow)
  #expect(try weekly(36 * 3_600) == .amberYellow)
  #expect(try weekly(12 * 3_600) == .coralRed)
  #expect(try weekly(2 * 3_600) == .urgentRed)

  let customHour = try #require(
    AgentRateWindow(
      id: "extra-0", label: "Extra model · 1-hour", usedPercent: 10,
      resetsAt: now.timeIntervalSince1970 + 1_200))
  #expect(customHour.classification == .custom(duration: 3_600))
  #expect(customHour.resetLevel(at: now) == .warmYellow)
}
