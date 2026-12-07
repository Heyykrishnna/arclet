import AppKit
import SwiftUI

struct AgentsPage: View {
  let controller: AgentUsageController
  let accent: Color
  let copy: (String) -> Void

  var body: some View {
    HStack(spacing: 9) {
      agentCard(.codex, session: controller.codex)
      agentCard(.claude, session: controller.claude)
    }
    .task {
      await refresh()
      var tick = 0
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(3)) } catch { return }
        tick += 1
        await controller.refreshLocal()
        if tick >= 15 {
          tick = 0
          await controller.refreshAccount()
        }
      }
    }
  }

  private func refresh(force: Bool = false) async {
    async let local: Void = controller.refreshLocal()
    async let account: Void = controller.refreshAccount(force: force)
    async let history: Void = controller.refreshHistory(force: force)
    _ = await (local, account, history)
  }

  private func agentCard(_ provider: AgentProvider, session: AgentSessionUsage?) -> some View {
    let account = provider == .codex ? controller.account : nil
    let reported = account?.windows ?? session?.windows ?? []
    let tint = provider == .codex ? accent : Color(red: 0.91, green: 0.61, blue: 0.45)
    return Card(tint: tint, padding: 11) {
      VStack(alignment: .leading, spacing: 7) {
        header(provider, session: session, plan: account?.plan)
        Rectangle().fill(Ink.line).frame(height: 1)
        AgentContextMeter(session: session, tint: tint)
        ScrollView {
          VStack(alignment: .leading, spacing: 8) {
            if reported.isEmpty {
              windowStatus(provider)
            } else {
              rateRows(reported, tint: tint)
            }
            AgentUsageChart(days: controller.history[provider] ?? [], tint: tint)
            if session != nil || account != nil {
              DisclosureGroup {
                if let session { sessionMetrics(session) }
                if let account { accountMetrics(account) }
              } label: {
                Text("Token details").font(.system(size: 10, weight: .medium))
                  .foregroundStyle(Ink.secondary)
              }
            }
            if let sample = account?.sampledAt ?? session?.sampledAt {
              let updated = sample.formatted(date: .abbreviated, time: .shortened)
              Text(
                provider == .claude && reported.isEmpty
                  ? "Local response · \(updated)" : "Updated \(updated)"
              )
              .font(.system(size: 9)).foregroundStyle(Ink.secondary)
            }
            if provider == .claude {
              claudeControls
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 4)
          .padding(.vertical, 3)
        }
        .scrollIndicators(.automatic)
      }
    }
  }

  private func rateRows(_ windows: [AgentRateWindow], tint: Color) -> some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      VStack(alignment: .leading, spacing: 6) {
        ForEach(windows) { window in
          AgentWindowRow(window: window, now: context.date, tint: tint)
        }
      }
    }
  }

  private func header(
    _ provider: AgentProvider, session: AgentSessionUsage?, plan: String?
  ) -> some View {
    HStack(spacing: 7) {
      AgentMark(provider: provider)
      VStack(alignment: .leading, spacing: 2) {
        Text(provider.rawValue)
          .font(.system(size: 13, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
        Text(session?.model ?? (plan.map { "\($0.capitalized) plan" } ?? "No recent model"))
          .font(.system(size: 10, weight: .medium))
          .foregroundStyle(Ink.secondary)
          .lineLimit(1)
          .help(session?.modelID ?? session?.model ?? provider.rawValue)
      }
      Spacer(minLength: 3)
      if provider == .codex {
        if controller.readingAccount {
          ProgressView().controlSize(.small).accessibilityLabel("Refreshing Codex usage")
        } else {
          GlyphButton(icon: "arrow.clockwise", title: "Refresh agent usage", size: 23) {
            Task { await refresh(force: true) }
          }
        }
      }
      if let plan, session?.model != nil {
        Text(plan.capitalized)
          .font(.system(size: 9, weight: .medium))
          .foregroundStyle(Ink.secondary)
          .lineLimit(1)
          .padding(.horizontal, 6)
          .padding(.vertical, 3)
          .background(Ink.field, in: Capsule())
      }
    }
    .frame(height: 27)
  }

  @ViewBuilder private func windowStatus(_ provider: AgentProvider) -> some View {
    if !controller.localLoaded {
      status("Reading local agent usage…")
    } else if provider == .codex {
      if controller.readingAccount {
        status("Checking your Codex plan limits…")
      } else if controller.accountUnavailable {
        status("Live Codex limits are unavailable. Sign in to Codex or continue a local session.")
      } else {
        status("Codex did not report a quota window for this account.")
      }
    } else {
      switch controller.claudeState {
      case .connected:
        status("Restart Claude Code and send a message to sync available plan limits.")
      case .ready, .custom:
        status("Connect the Claude Code status line to see plan limits and reset times.")
      case .unavailable:
        status("Start Claude Code locally to make its usage available.")
      }
    }
  }

  @ViewBuilder private func sessionMetrics(_ session: AgentSessionUsage) -> some View {
    if let usage = session.tokens {
      let total = usage.total.map { "\($0.formatted()) tokens" }
      if let total { metric(usage.label, total) }
      DisclosureGroup {
        VStack(alignment: .leading, spacing: 4) {
          if let input = usage.input { metric("Input", input.formatted()) }
          if let output = usage.output { metric("Output", output.formatted()) }
          if let cached = usage.cached { metric("Cached input", cached.formatted()) }
          if let reasoning = usage.reasoning { metric("Reasoning", reasoning.formatted()) }
          if let effort = session.effort { metric("Effort", effort.capitalized) }
          if let model = session.modelID, model != session.model { metric("Model", model) }
        }
        .padding(.top, 3)
      } label: {
        Text("Token breakdown").font(.system(size: 10, weight: .medium)).foregroundStyle(
          Ink.secondary)
      }
    }
  }

  @ViewBuilder private func accountMetrics(_ account: CodexAccountUsage) -> some View {
    if let today = account.todayTokens { metric("Today", "\(today.formatted()) tokens") }
    if let lifetime = account.lifetimeTokens {
      metric("Lifetime", "\(lifetime.formatted()) tokens")
    }
    if let credits = account.resetCredits { metric("Reset credits", credits.formatted()) }
  }

  @ViewBuilder private var claudeControls: some View {
    if let error = controller.claudeError { status(error) }
    switch controller.claudeState {
    case .ready:
      ActionButton(
        title: "Connect Claude Code", icon: "link", tint: accent,
        pendingTitle: controller.configuringClaude ? "Connecting…" : nil
      ) {
        Task { await controller.configureClaude(enabled: true) }
      }
      .help("Adds an Arclet status line to your local Claude Code settings.")
    case .connected:
      ActionButton(
        title: "Disconnect", icon: "link.badge.minus", tint: accent,
        pendingTitle: controller.configuringClaude ? "Disconnecting…" : nil
      ) {
        Task { await controller.configureClaude(enabled: false) }
      }
      .help("Removes the Arclet status line from your local Claude Code settings.")
    case .custom:
      if let pipeline = controller.bridgePipeline {
        ActionButton(title: "Copy bridge command", icon: "doc.on.doc") { copy(pipeline) }
          .help("Feeds usage to Arclet while preserving the JSON for your existing status line.")
      }
    case .unavailable:
      EmptyView()
    }
  }

  private func metric(_ label: String, _ value: String) -> some View {
    HStack(spacing: 6) {
      Text(label).foregroundStyle(Ink.secondary)
      Spacer(minLength: 2)
      Text(value).foregroundStyle(Ink.text).monospacedDigit().lineLimit(1)
    }
    .font(.system(size: 10, weight: .medium))
    .accessibilityElement(children: .combine)
  }

  private func status(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 10))
      .foregroundStyle(Ink.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }
}

private struct AgentMark: View {
  let provider: AgentProvider
  private static let icons: [AgentProvider: NSImage] = Dictionary(
    uniqueKeysWithValues: AgentProvider.allCases.compactMap { provider in
      NSWorkspace.shared.urlForApplication(withBundleIdentifier: provider.applicationID)
        .map { (provider, NSWorkspace.shared.icon(forFile: $0.path)) }
    })

  var body: some View {
    Group {
      if let icon = Self.icons[provider] {
        Image(nsImage: icon).resizable().scaledToFit()
      } else {
        Image(systemName: provider == .codex ? "terminal.fill" : "sparkle")
          .font(.system(size: 15, weight: .semibold))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(Ink.field, in: RoundedRectangle(cornerRadius: 7))
      }
    }
    .frame(width: 27, height: 27)
    .accessibilityHidden(true)
  }
}

private struct AgentWindowRow: View {
  let window: AgentRateWindow
  let now: Date
  let tint: Color

  var body: some View {
    let elapsed = window.elapsed(at: now)
    let percent = min(100, max(0, window.usedPercent))
    let fill = percent / 100
    VStack(alignment: .leading, spacing: 4) {
      if !elapsed {
        Capsule().fill(Ink.field)
          .overlay(alignment: .leading) {
            Capsule().fill(tint)
              .scaleEffect(x: fill, anchor: .leading)
          }
          .frame(height: 5)
          .accessibilityHidden(true)
      }
      HStack(spacing: 5) {
        Text(
          elapsed
            ? window.label
            : "\(percent.formatted(.number.precision(.fractionLength(0...1))))% · \(window.label)"
        )
        .lineLimit(1)
        Spacer(minLength: 2)
        if let reset = window.resetsAt {
          Text(elapsed ? "Awaiting reset data" : "Resets \(countdown(to: reset))")
            .lineLimit(1)
            .help(reset.formatted(date: .abbreviated, time: .standard))
        }
        if !elapsed {
          Image(systemName: percent >= 90 ? "exclamationmark.circle.fill" : "circle.fill")
            .font(.system(size: 6))
            .foregroundStyle(percent >= 90 ? .orange : .green)
            .accessibilityLabel(percent >= 90 ? "Near usage limit" : "Usage available")
        }
      }
      .font(.system(size: 9, weight: .medium))
      .foregroundStyle(Ink.secondary)
      .monospacedDigit()
    }
    .accessibilityElement(children: .combine)
  }

  private func countdown(to reset: Date) -> String {
    let seconds = max(1, reset.timeIntervalSince(now).rounded(.up))
    return Duration.seconds(seconds).formatted(
      .units(
        allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2,
        zeroValueUnits: .hide, fractionalPart: .hide)
    )
  }
}
