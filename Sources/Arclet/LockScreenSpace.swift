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
