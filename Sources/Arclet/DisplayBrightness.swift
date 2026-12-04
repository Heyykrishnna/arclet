import AppKit
import CoreGraphics
import Darwin
import Observation

@MainActor @Observable
final class DisplayBrightness {
  private typealias Getter =
    @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
  private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32
  private typealias Capability = @convention(c) (CGDirectDisplayID) -> Bool

  private static let library = dlopen(
    "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
    RTLD_LAZY | RTLD_LOCAL)
  private static let getter: Getter? = library.flatMap { dlsym($0, "DisplayServicesGetBrightness") }
    .map { unsafeBitCast($0, to: Getter.self) }
  private static let setter: Setter? = library.flatMap { dlsym($0, "DisplayServicesSetBrightness") }
    .map { unsafeBitCast($0, to: Setter.self) }
  private static let supports: Capability? = library.flatMap {
    dlsym($0, "DisplayServicesCanChangeBrightness")
  }
  .map { unsafeBitCast($0, to: Capability.self) }

  private var display: CGDirectDisplayID?
  private(set) var level: Double?
  private(set) var message: String?

  func refresh(displayID: Int) -> Double? {
    let target = CGDirectDisplayID(exactly: displayID)
    let previous = display == target ? level : nil
    if display != target { message = nil }
    display = target
    var value: Float = 0
    guard let target, let getter = Self.getter, Self.setter != nil,
      Self.supports?(target) != false, getter(target, &value) == 0, (0...1).contains(value)
    else {
      if level != nil { level = nil }
      return nil
    }
    let updated = Double(value)
    guard level != updated else { return nil }
    level = updated
    guard let previous, abs(previous - updated) >= 0.01 else { return nil }
    return updated
  }

  func set(_ value: Double) {
    guard let display, level != nil, value.isFinite, let setter = Self.setter else { return }
    let updated = min(1, max(0, value))
    if setter(display, Float(updated)) == 0 {
      level = updated
      message = nil
    } else {
      message = "macOS could not adjust this display."
    }
  }
}
