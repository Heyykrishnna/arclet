import Darwin
import Foundation
import Observation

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

  mutating func sample() -> SystemMonitorReading {
    let time = ProcessInfo.processInfo.systemUptime
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    let ticks = Self.cpuTicks(on: host)
    let usage = previous.flatMap { old in
      time - old.time < 5 ? ticks?.usage(since: old.ticks) : nil
    }
    previous = ticks.map { (time, $0) }
    return SystemMonitorReading(time: time, cpu: usage, memory: Self.memoryUsage(on: host))
  }

  private static func cpuTicks(on host: host_t) -> SystemCPUTicks? {
    var info = host_cpu_load_info_data_t()
    let expected = MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size
    var count = mach_msg_type_number_t(expected)
    let result = withUnsafeMutablePointer(to: &info) { pointer in
      pointer.withMemoryRebound(to: integer_t.self, capacity: expected) {
        host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
      }
    }
    guard result == KERN_SUCCESS, count == expected else { return nil }
    let (user, system, idle, nice) = info.cpu_ticks
    return SystemCPUTicks(user: user, system: system, idle: idle, nice: nice)
  }

  private static func memoryUsage(on host: host_t) -> SystemMemoryUsage? {
    var stats = vm_statistics64_data_t()
    let capacity = MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.size
    var count = mach_msg_type_number_t(capacity)
    let result = withUnsafeMutablePointer(to: &stats) { pointer in
      pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        host_statistics64(host, HOST_VM_INFO64, $0, &count)
      }
    }
    var pageSize: vm_size_t = 0
    guard result == KERN_SUCCESS,
      host_page_size(host, &pageSize) == KERN_SUCCESS,
      let lastField = MemoryLayout<vm_statistics64_data_t>.offset(of: \.internal_page_count),
      Int(count) * MemoryLayout<integer_t>.size >= lastField + MemoryLayout<natural_t>.size
    else { return nil }
    return SystemMemoryUsage(
      internalPages: stats.internal_page_count, wiredPages: stats.wire_count,
      compressedPages: stats.compressor_page_count, purgeablePages: stats.purgeable_count,
      pageSize: UInt64(pageSize), physicalMemory: ProcessInfo.processInfo.physicalMemory)
  }
}

@MainActor
@Observable
final class SystemMonitorController {
  private(set) var readings: [SystemMonitorReading] = []
  private var sampler = SystemMonitorSampler()
  private var timer: Timer?
  private var activity: NSObjectProtocol?
  private let sampleReading: (@MainActor () -> SystemMonitorReading)?

  init(sampleReading: (@MainActor () -> SystemMonitorReading)? = nil) {
    self.sampleReading = sampleReading
  }

  var isRunning: Bool { timer != nil }

  func start(interval: TimeInterval = 1.0) {
    guard timer == nil else { return }
    if activity == nil {
      activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep,
        reason: "Track background CPU and memory history")
    }
    recordSample()
    let scheduled = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.recordSample() }
    }
    scheduled.tolerance = min(0.12, interval * 0.12)
    RunLoop.main.add(scheduled, forMode: .common)
    timer = scheduled
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    if let activity {
      ProcessInfo.processInfo.endActivity(activity)
      self.activity = nil
    }
  }

  func recordSample() {
    let reading = sampleReading?() ?? sampler.sample()
    let cutoff = reading.time - SystemMonitorSampler.historyDuration
    var next = Array(readings.drop(while: { $0.time < cutoff }))
    if let last = next.last, reading.time < last.time {
      next.removeAll(keepingCapacity: true)
    }
    next.append(reading)
    readings = next
  }
}
