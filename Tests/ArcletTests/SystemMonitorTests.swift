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

