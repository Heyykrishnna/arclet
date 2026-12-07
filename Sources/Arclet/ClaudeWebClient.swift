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

  func hasSession() async -> Bool {
    if isMarkedConnected { return true }
    let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
    let hasCookie = cookies.contains { cookie in
      cookie.domain.hasSuffix("claude.ai") && cookie.name == "sessionKey" && !cookie.value.isEmpty
    }
    if hasCookie { defaults.set(true, forKey: Self.connectedKey) }
    return hasCookie
  }

  func connect() async -> SyncResult {
    if let existing = loginContinuation {
      existing.resume(returning: .cancelled)
      loginContinuation = nil
    }
    cleanupLoginWindow()

    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .default()
    let webView = WKWebView(
      frame: NSRect(x: 0, y: 0, width: 480, height: 680), configuration: configuration)
    webView.customUserAgent = Self.safariUserAgent
    webView.navigationDelegate = self
    webView.uiDelegate = self
    loginWebView = webView

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 480, height: 680),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered, defer: false)
    window.title = "Connect Claude"
    window.isReleasedWhenClosed = false
    window.contentMinSize = NSSize(width: 400, height: 520)
    window.contentView = webView
    window.delegate = self
    window.center()
    loginWindow = window

    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    webView.load(URLRequest(url: Self.loginURL))

    return await withCheckedContinuation { continuation in
      loginContinuation = continuation
      loginPollTask = Task { @MainActor [weak self] in
        while !Task.isCancelled {
          do { try await Task.sleep(for: .seconds(2)) } catch { return }
          guard let self, !self.loginFinishRequested,
            let webView = self.loginWebView,
            webView.url?.host?.hasSuffix("claude.ai") == true
          else { continue }
          await self.checkLoginCompletion(using: webView)
        }
      }
    }
  }

  func fetchUsage() async -> SyncResult {
    guard await hasSession() else { return .unauthorized }
    let webView = ensureBackgroundWebView()
    if webView.url?.host?.hasSuffix("claude.ai") != true {
      let loaded = await navigate(webView, to: Self.organizationsURL)
      guard loaded else { return .unavailable }
    }
    let result = await evaluateUsageFetch(on: webView)
    if case .unavailable = result {
      let reloaded = await navigate(webView, to: Self.organizationsURL)
      guard reloaded else { return .unavailable }
      return await evaluateUsageFetch(on: webView)
    }
    if case .unauthorized = result {
      defaults.set(false, forKey: Self.connectedKey)
    }
    return result
  }

  func disconnect() async {
    defaults.set(false, forKey: Self.connectedKey)
    cleanupLoginWindow()
    backgroundWebView?.stopLoading()
    backgroundWebView = nil
    let store = WKWebsiteDataStore.default()
    let records = await store.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
    let claudeRecords = records.filter { record in
      let name = record.displayName.lowercased()
      return name.contains("claude.ai") || name.contains("anthropic")
    }
    if !claudeRecords.isEmpty {
      await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: claudeRecords)
    }
    let cookies = await store.httpCookieStore.allCookies()
    for cookie in cookies where cookie.domain.lowercased().contains("claude.ai") {
      await store.httpCookieStore.deleteCookie(cookie)
    }
  }

  private func ensureBackgroundWebView() -> WKWebView {
    if let backgroundWebView { return backgroundWebView }
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .default()
    let webView = WKWebView(
      frame: NSRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
    webView.customUserAgent = Self.safariUserAgent
    webView.navigationDelegate = self
    backgroundWebView = webView
    return webView
  }

  private func navigate(_ webView: WKWebView, to url: URL) async -> Bool {
    if let pending = navigationContinuation {
      navigationContinuation = nil
      pending.resume(returning: false)
    }
    navigationTimeoutTask?.cancel()
    return await withCheckedContinuation { continuation in
      navigationContinuation = continuation
      navigationTimeoutTask = Task { @MainActor [weak self] in
        do { try await Task.sleep(for: .seconds(12)) } catch { return }
        self?.finishBackgroundNavigation(success: false)
      }
      webView.load(URLRequest(url: url))
    }
  }

  private func finishBackgroundNavigation(success: Bool) {
    navigationTimeoutTask?.cancel()
    navigationTimeoutTask = nil
    guard let continuation = navigationContinuation else { return }
    navigationContinuation = nil
    continuation.resume(returning: success)
  }

  private func checkLoginCompletion(using webView: WKWebView) async {
    guard loginContinuation != nil, !loginFinishRequested, !isCheckingLogin else { return }
    isCheckingLogin = true
    defer { isCheckingLogin = false }
    let result = await evaluateUsageFetch(on: webView)
    guard case .connected(let usage) = result, let continuation = loginContinuation else { return }
    loginFinishRequested = true
    loginContinuation = nil
    defaults.set(true, forKey: Self.connectedKey)
    cleanupLoginWindow()
    continuation.resume(returning: .connected(usage))
  }

  private func evaluateUsageFetch(on webView: WKWebView) async -> SyncResult {
    let organizationsScript = """
      const response = await fetch('/api/organizations', { credentials: 'include', cache: 'no-store' });
      const body = await response.text();
      return { status: response.status, body };
      """
    guard
      let rawOrgs = try? await webView.callAsyncJavaScript(
        organizationsScript, arguments: [:], in: nil, contentWorld: .page) as? [String: Any],
      let orgStatus = rawOrgs["status"] as? Int
    else {
      return .unavailable
    }
    if orgStatus == 401 { return .unauthorized }
    guard (200...299).contains(orgStatus),
      let orgsBody = rawOrgs["body"] as? String,
      let organization = ClaudeAccountUsage.selectOrganization(from: Data(orgsBody.utf8))
    else {
      return .unavailable
    }

    let usageScript = """
      const response = await fetch('/api/organizations/' + encodeURIComponent(orgId) + '/usage', {
        credentials: 'include',
        cache: 'no-store'
      });
      const body = await response.text();
      return { status: response.status, body };
      """
    guard
      let rawUsage = try? await webView.callAsyncJavaScript(
        usageScript, arguments: ["orgId": organization.uuid], in: nil, contentWorld: .page)
        as? [String: Any],
      let usageStatus = rawUsage["status"] as? Int
    else {
      return .unavailable
    }
    if usageStatus == 401 { return .unauthorized }
    guard (200...299).contains(usageStatus), let usageBody = rawUsage["body"] as? String else {
      return .unavailable
    }
    let parsed = ClaudeAccountUsage.parseUsage(
      Data(usageBody.utf8), plan: organization.plan, sampledAt: .now)
    defaults.set(true, forKey: Self.connectedKey)
    return .connected(
      parsed ?? ClaudeAccountUsage(sampledAt: .now, windows: [], plan: organization.plan))
  }

  private func cleanupLoginWindow() {
    loginPollTask?.cancel()
    loginPollTask = nil
    loginFinishRequested = false
    for popup in popupWindows.values {
      popup.delegate = nil
      popup.close()
    }
    popupWindows.removeAll()
    loginWebView?.stopLoading()
    loginWebView?.navigationDelegate = nil
    loginWebView?.uiDelegate = nil
    loginWebView = nil
    loginWindow?.delegate = nil
    loginWindow?.close()
    loginWindow = nil
  }
}

extension ClaudeWebClient: WKNavigationDelegate {
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    if webView === backgroundWebView {
      finishBackgroundNavigation(success: true)
    } else if webView === loginWebView, webView.url?.host?.hasSuffix("claude.ai") == true {
      Task { @MainActor [weak self] in
        guard let self, let current = self.loginWebView else { return }
        await self.checkLoginCompletion(using: current)
      }
    }
  }

  func webView(
    _ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error
  ) {
    if webView === backgroundWebView { finishBackgroundNavigation(success: false) }
  }

  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: any Error
  ) {
    if webView === backgroundWebView { finishBackgroundNavigation(success: false) }
  }
}

extension ClaudeWebClient: WKUIDelegate {
  func webView(
    _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    let popup = WKWebView(
      frame: NSRect(x: 0, y: 0, width: 460, height: 640), configuration: configuration)
    popup.customUserAgent = Self.safariUserAgent
    popup.uiDelegate = self
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 460, height: 640),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered, defer: false)
    window.title = "Sign in to Claude"
    window.isReleasedWhenClosed = false
    window.contentView = popup
    window.delegate = self
    if let parent = loginWindow {
      let origin = NSPoint(
        x: parent.frame.midX - window.frame.width / 2,
        y: parent.frame.midY - window.frame.height / 2)
      window.setFrameOrigin(origin)
    } else {
      window.center()
    }
    popupWindows[ObjectIdentifier(popup)] = window
    window.makeKeyAndOrderFront(nil)
    return popup
  }

  func webViewDidClose(_ webView: WKWebView) {
    let id = ObjectIdentifier(webView)
    if let window = popupWindows.removeValue(forKey: id) {
      window.delegate = nil
      window.close()
    }
  }
}

extension ClaudeWebClient: NSWindowDelegate {
  func windowWillClose(_ notification: Notification) {
    guard let window = notification.object as? NSWindow else { return }
    if window === loginWindow {
      if let continuation = loginContinuation {
        loginContinuation = nil
        cleanupLoginWindow()
        continuation.resume(returning: .cancelled)
      } else {
        cleanupLoginWindow()
      }
      return
    }
    for (key, popupWindow) in popupWindows where popupWindow === window {
      popupWindows.removeValue(forKey: key)
      break
    }
  }
}
