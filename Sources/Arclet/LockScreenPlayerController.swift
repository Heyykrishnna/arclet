import AppKit
import OSLog
import SwiftUI

struct LockScreenPlayerLayout: Equatable {
  let frame: CGRect
  let showsLyrics: Bool

  init?(screen: CGRect, wantsLyrics: Bool) {
    let width = min(366, (screen.width * 0.34 - 24).rounded(.down))
    let bottom = (screen.minY + screen.height * 0.28).rounded(.up)
    let top = (screen.maxY - screen.height * 0.29).rounded(.down)
    let availableHeight = top - bottom
    guard width >= 244, availableHeight >= 142 else { return nil }
    showsLyrics = wantsLyrics && availableHeight >= 262
