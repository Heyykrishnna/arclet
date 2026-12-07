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
