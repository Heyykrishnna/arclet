import CoreGraphics
import Foundation

@MainActor
final class LockScreenSpace {
  private typealias Connection = @convention(c) () -> Int32
  private typealias Create = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
  private typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
  private typealias Show = @convention(c) (Int32, CFArray) -> Int32
  private typealias MoveWindows = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32
  private typealias Destroy = @convention(c) (Int32, UInt64) -> Void

  private struct Functions {
    let connection: Connection
    let create: Create
    let setLevel: SetLevel
    let show: Show
    let moveWindows: MoveWindows
    let destroy: Destroy

    init?() {
      guard
        let library = dlopen(
          "/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_LAZY)
      else { return nil }
      guard let connection = dlsym(library, "SLSMainConnectionID"),
        let create = dlsym(library, "SLSSpaceCreate"),
        let setLevel = dlsym(library, "SLSSpaceSetAbsoluteLevel"),
        let show = dlsym(library, "SLSShowSpaces"),
        let moveWindows = dlsym(library, "SLSSpaceAddWindowsAndRemoveFromSpaces"),
        let destroy = dlsym(library, "SLSSpaceDestroy")
      else {
        dlclose(library)
        return nil
      }
      self.connection = unsafeBitCast(connection, to: Connection.self)
      self.create = unsafeBitCast(create, to: Create.self)
      self.setLevel = unsafeBitCast(setLevel, to: SetLevel.self)
      self.show = unsafeBitCast(show, to: Show.self)
      self.moveWindows = unsafeBitCast(moveWindows, to: MoveWindows.self)
      self.destroy = unsafeBitCast(destroy, to: Destroy.self)
    }
  }

  private static let functions = Functions()
  private static let notificationCenterLevel: Int32 = 400
  private static let existingUserSpaces: Int32 = 7
  private let functions: Functions
  private let connection: Int32
  private var space: UInt64

  static var isSupported: Bool { functions != nil }

  static var isCurrentSessionLocked: Bool {
    guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
    return session[kCGSessionOnConsoleKey as String] as? Bool == true
      && session[kCGSessionLoginDoneKey as String] as? Bool == true
      && session["CGSSessionScreenIsLocked"] as? Bool == true
  }

  init?() {
    guard Self.isCurrentSessionLocked, let functions = Self.functions else { return nil }
    let connection = functions.connection()
    guard connection > 0 else { return nil }
    let space = functions.create(connection, 1, nil)
    guard space > 0 else { return nil }
    guard functions.setLevel(connection, space, Self.notificationCenterLevel) == 0 else {
      functions.destroy(connection, space)
      return nil
    }
    self.functions = functions
    self.connection = connection
    self.space = space
  }

  func present(windowNumber: Int) -> Bool {
    guard space > 0, windowNumber > 0, Self.isCurrentSessionLocked else { return false }
    return functions.show(connection, [NSNumber(value: space)] as CFArray) == 0
      && functions.moveWindows(
        connection, space, [NSNumber(value: windowNumber)] as CFArray, Self.existingUserSpaces) == 0
  }

  func invalidate() {
    guard space > 0 else { return }
    functions.destroy(connection, space)
    space = 0
  }
}
