import Darwin
import Foundation

struct SystemMonitorReading: Equatable {
  let time: TimeInterval
  let cpu: Double?
  let memory: SystemMemoryUsage?
}

struct SystemMemoryUsage: Equatable {
  let usedBytes: UInt64
  let totalBytes: UInt64

  var fraction: Double { Double(usedBytes) / Double(totalBytes) }

  init?(
    internalPages: UInt32, wiredPages: UInt32, compressedPages: UInt32, purgeablePages: UInt32,
    pageSize: UInt64, physicalMemory: UInt64
  ) {
    guard pageSize > 0, physicalMemory > 0 else { return nil }
    let resident = UInt64(internalPages) + UInt64(wiredPages) + UInt64(compressedPages)
    let usedPages = resident - min(resident, UInt64(purgeablePages))
    guard usedPages <= physicalMemory / pageSize else { return nil }
    usedBytes = usedPages * pageSize
    totalBytes = physicalMemory
  }
}

struct SystemCPUTicks {
  let user: UInt32
  let system: UInt32
  let idle: UInt32
  let nice: UInt32

  func usage(since previous: Self) -> Double? {
    let busy =
      UInt64(user &- previous.user) + UInt64(system &- previous.system)
      + UInt64(nice &- previous.nice)
    let total = busy + UInt64(idle &- previous.idle)
    return total == 0 ? nil : Double(busy) / Double(total)
  }
}

struct SystemMonitorSampler {
  static let historyDuration: TimeInterval = 60

  private var previous: (time: TimeInterval, ticks: SystemCPUTicks)?
