import AppKit
import SwiftUI

enum FloatingPlayerLayout {
  enum Presentation {
    case idle, compact, lyrics

    init(showsLyrics: Bool, hasTrack: Bool) {
      self = showsLyrics ? .lyrics : hasTrack ? .compact : .idle
    }

    var height: CGFloat {
      switch self {
      case .idle: 64
      case .compact: 142
      case .lyrics: 386
      }
    }
