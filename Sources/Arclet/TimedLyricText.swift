import SwiftUI

struct TimedLyricText: View {
  let line: LyricLine
  let track: Track
  let elapsed: Double
  let animates: Bool
  var advances = true
  @Environment(\.colorSchemeContrast) private var contrast

  private var unsungOpacity: Double { contrast == .increased ? 0.8 : 0.54 }

