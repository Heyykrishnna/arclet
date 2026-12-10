import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func lowBatteryAlertsFireOnceAtEachThresholdWhileDischarging() {
  var alerts = LowBatteryAlerts()

  #expect(alerts.update(.init(percent: 16, charging: false)) == nil)
  #expect(alerts.update(.init(percent: 15, charging: false)) == .low)
  #expect(alerts.update(.init(percent: 15, charging: false)) == nil)
  #expect(alerts.update(nil) == nil)
  #expect(alerts.update(.init(percent: 14, charging: false)) == nil)
  #expect(alerts.update(.init(percent: 10, charging: false)) == .veryLow)
  #expect(alerts.update(.init(percent: 9, charging: false)) == nil)
  #expect(alerts.update(.init(percent: 5, charging: false)) == .critical)
  #expect(alerts.update(.init(percent: 4, charging: false)) == nil)
}

@Test
func lowBatteryAlertsUseMostUrgentLevelAndRearmOnlyAfterChargeRecovery() {
  var alerts = LowBatteryAlerts()
  #expect(alerts.update(.init(percent: 4, charging: true)) == nil)
  #expect(alerts.update(.init(percent: 4, charging: false)) == .critical)
  #expect(alerts.update(.init(percent: 8, charging: false)) == nil)
  #expect(alerts.update(.init(percent: 6, charging: false, onACPower: true)) == nil)
  #expect(alerts.update(.init(percent: 5, charging: false)) == nil)
  #expect(alerts.update(.init(percent: 8, charging: true)) == nil)
  #expect(alerts.update(.init(percent: 8, charging: false)) == nil)
  #expect(alerts.update(.init(percent: 5, charging: false)) == .critical)
  #expect(alerts.update(.init(percent: 17, charging: true)) == nil)
  #expect(alerts.update(.init(percent: 13, charging: false)) == .low)
  #expect(alerts.update(.init(percent: 9, charging: false)) == .veryLow)
}

@Test @MainActor
func lowBatteryNoticeTakesPrecedenceAndTracksLivePercentages() throws {
  let suite = "app.arclet.low-battery-alerts.\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let workspace = Workspace(defaults: defaults)
  workspace.compactNotice = .brightness(0.42)
  workspace.battery = .init(percent: 10, charging: false)
  workspace.lowBatteryAlert = .veryLow
  #expect(workspace.visibleCompactNotice == .lowBattery(.veryLow, percent: 10))
  workspace.battery = .init(percent: 9, charging: false)
  #expect(workspace.visibleCompactNotice?.summary == "Low battery, 9% remaining")
  workspace.battery = .init(percent: 9, charging: false, onACPower: true)
  #expect(workspace.visibleCompactNotice == .brightness(0.42))
}

@Test @MainActor
func lowBatteryAlertsRenderAtTheBrightnessNoticeDimensions() throws {
  let layout = PanelLayout()
  let width = layout.compactSize(showsPower: false, showsBottomRow: true).width
  let notices: [NotchNotice] = [
    .brightness(0.62), .lowBattery(.low, percent: 15),
    .lowBattery(.veryLow, percent: 10), .lowBattery(.critical, percent: 5),
  ]
  let view = VStack(spacing: 0) {
    ForEach(notices.indices, id: \.self) { index in
      NotchNoticeRow(notice: notices[index], accent: .cyan, now: Date())
    }
  }
  .frame(width: width)
  .background(.black)
  let image = try #require(ImageRenderer(content: view).cgImage)
  #expect(image.width == Int(width))
  #expect(image.height == Int(PanelLayout.noticeHeight) * notices.count)
  if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
    let png = try #require(
      NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    let url = URL(fileURLWithPath: directory).appendingPathComponent("low-battery-alerts.png")
    try png.write(to: url)
  }
}
