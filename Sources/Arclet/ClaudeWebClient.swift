import AppKit
import Foundation
import WebKit

@MainActor
final class ClaudeWebClient: NSObject {
  enum SyncResult: Sendable {
    case connected(ClaudeAccountUsage)
    case unauthorized
    case unavailable
    case cancelled
  }

  private static let connectedKey = "arclet.claude.accountConnected"
  private static let loginURL = URL(string: "https://claude.ai/login")!
  private static let organizationsURL = URL(string: "https://claude.ai/api/organizations")!
  private static let safariUserAgent =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"

  private let defaults: UserDefaults
  private var backgroundWebView: WKWebView?
  private var navigationContinuation: CheckedContinuation<Bool, Never>?
  private var navigationTimeoutTask: Task<Void, Never>?

  private var loginWindow: NSWindow?
  private var loginWebView: WKWebView?
  private var loginContinuation: CheckedContinuation<SyncResult, Never>?
  private var loginPollTask: Task<Void, Never>?
  private var loginFinishRequested = false
  private var isCheckingLogin = false
  private var popupWindows: [ObjectIdentifier: NSWindow] = [:]

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    super.init()
  }

  var isMarkedConnected: Bool {
    defaults.bool(forKey: Self.connectedKey)
  }

