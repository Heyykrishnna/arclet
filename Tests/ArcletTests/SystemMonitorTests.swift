import AppKit
import SwiftUI
import Testing

@testable import Arclet

@Test
func systemCPUUsesIntervalDeltasAcrossAllTickStates() {
  let previous = SystemCPUTicks(user: .max - 4, system: 500, idle: 800, nice: 40)
  let current = SystemCPUTicks(user: 5, system: 520, idle: 860, nice: 50)
  #expect(current.usage(since: previous) == 0.4)
  #expect(previous.usage(since: previous) == nil)
}

@Test
func systemMemoryCountsResidentWiredAndCompressedPagesMinusPurgeable() throws {
  let usage = try #require(
    SystemMemoryUsage(
      internalPages: 30, wiredPages: 10, compressedPages: 5, purgeablePages: 5, pageSize: 4096,
      physicalMemory: 409_600))
  #expect(usage.usedBytes == 163_840)
  #expect(usage.fraction == 0.4)
  #expect(
    SystemMemoryUsage(
      internalPages: 100, wiredPages: 30, compressedPages: 5, purgeablePages: 5, pageSize: 4096,
      physicalMemory: 409_600) == nil)
  #expect(
    SystemMemoryUsage(
      internalPages: 0, wiredPages: 0, compressedPages: 0, purgeablePages: 0, pageSize: 4096,
      physicalMemory: 0) == nil)
}

@Test @MainActor
func monitorRendersMeasuredSeriesAndUnavailableSamples() async throws {
  let usage = try #require(
    SystemMemoryUsage(
      internalPages: 50, wiredPages: 20, compressedPages: 10, purgeablePages: 2, pageSize: 4096,
      physicalMemory: 409_600))
  let readings: [SystemMonitorReading] = (0...60).map { (tick: Int) in
    let cpu: Double? = tick == 29 ? nil : Double(tick % 8 + 12) / 100
    return SystemMonitorReading(time: Double(tick), cpu: cpu, memory: usage)
  }
  for (name, series) in [("history", readings), ("waiting", [])] {
    let size = CGSize(width: 155, height: 160)
    let bitmap = try await renderNotchWidget(
      SystemMonitorReadings(readings: series)
        .background(.black).environment(\.colorScheme, .dark)
        .environment(\.notchWindowGlassEnabled, false),
      size: size)
    #expect(bitmap.size == size)
    let x = bitmap.pixelsWide / 4
    let midpoint = bitmap.pixelsHigh / 2
    let gap = try #require(bitmap.colorAt(x: x, y: midpoint)?.usingColorSpace(.sRGB))
    let above = try #require(bitmap.colorAt(x: x, y: midpoint - 12)?.usingColorSpace(.sRGB))
    let below = try #require(bitmap.colorAt(x: x, y: midpoint + 12)?.usingColorSpace(.sRGB))
    #expect(gap.redComponent == 0)
    #expect(above.redComponent > gap.redComponent)
    #expect(below.redComponent > gap.redComponent)
    if let directory = ProcessInfo.processInfo.environment["ARCLET_VISUAL_QA_DIR"] {
      let url = URL(fileURLWithPath: directory).appendingPathComponent("system-monitor-\(name).png")
      let png = try #require(bitmap.representation(using: .png, properties: [:]))
      try png.write(to: url)
    }
  }
}
