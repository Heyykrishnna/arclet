import AVFoundation
import AppKit
import ApplicationServices
import Foundation

enum LocalMediaFile {
  static let mediaExtensions: Set<String> = [
    "mp4", "m4v", "mov", "mkv", "webm", "avi", "ts", "m2ts",
    "mp3", "m4a", "aac", "flac", "wav", "ogg", "opus", "alac",
  ]

  static func isMediaFileURL(_ url: URL) -> Bool {
    guard url.isFileURL else { return false }
    let ext = url.pathExtension.lowercased()
    return !ext.isEmpty && mediaExtensions.contains(ext)
  }

  static func cleanTitle(_ raw: String, fileURL: URL? = nil, playerName: String? = nil) -> String {
    var title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if let playerName {
      for separator in [" — ", " – ", " - "] {
        let suffix = separator + playerName
        if title.hasSuffix(suffix) {
          let stripped = String(title.dropLast(suffix.count)).trimmingCharacters(
            in: .whitespacesAndNewlines)
          if !stripped.isEmpty { title = stripped }
        }
      }
      if title.hasSuffix(" - VLC media player") {
        let stripped = String(title.dropLast(" - VLC media player".count)).trimmingCharacters(
          in: .whitespacesAndNewlines)
        if !stripped.isEmpty { title = stripped }
      }
    }
    if title.isEmpty, let fileURL {
      let decoded = fileURL.lastPathComponent.removingPercentEncoding ?? fileURL.lastPathComponent
      title = decoded
    }
    if !title.isEmpty {
      let ext = (title as NSString).pathExtension.lowercased()
      if mediaExtensions.contains(ext) {
        let trimmed = (title as NSString).deletingPathExtension
        if !trimmed.isEmpty { title = trimmed }
      }
    }
    if let decoded = title.removingPercentEncoding, title.contains("%") {
      let ext = (decoded as NSString).pathExtension.lowercased()
      title = mediaExtensions.contains(ext) ? (decoded as NSString).deletingPathExtension : decoded
    }
    return title.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func fileURL(fromPathOrURL raw: String) -> URL? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if trimmed.hasPrefix("file://"), let url = URL(string: trimmed), url.isFileURL {
      return url
    }
    if trimmed.hasPrefix("/") {
      return URL(fileURLWithPath: trimmed)
    }
    return nil
  }
}

enum LocalMediaArtwork {
  static func duration(for fileURL: URL) async -> Double {
    guard isReadableRegularFile(fileURL) else { return 0 }
    let asset = AVURLAsset(url: fileURL)
    let rawDuration = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
    return rawDuration.isFinite && rawDuration > 0 ? rawDuration : 0
  }

  static func load(for fileURL: URL) async -> (artwork: Data?, duration: Double) {
    guard isReadableRegularFile(fileURL) else { return (nil, 0) }

    let asset = AVURLAsset(url: fileURL)
    let rawDuration = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
    let duration = rawDuration.isFinite && rawDuration > 0 ? rawDuration : 0

    if let metadata = try? await asset.load(.commonMetadata) {
      for item in metadata where item.commonKey == .commonKeyArtwork {
        if let data = try? await item.load(.dataValue),
          data.count <= 8_000_000,
          let image = NSImage(data: data), image.isValid, image.size.width > 0,
          image.size.height > 0
        {
          return (data, duration)
        }
      }
    }

    guard let videoTracks = try? await asset.loadTracks(withMediaType: .video),
      !videoTracks.isEmpty
    else {
      return (nil, duration)
    }

    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 480, height: 480)
    let preferredSeconds = duration > 0 ? min(12, max(0.5, duration * 0.12)) : 0.5
    let candidateTimes = [
      CMTime(seconds: preferredSeconds, preferredTimescale: 600),
      .zero,
    ]
    for time in candidateTimes {
      if let cgImage = try? await generator.image(at: time).image {
        let rep = NSBitmapImageRep(cgImage: cgImage)
        if let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
          return (data, duration)
        }
      }
    }
    return (nil, duration)
  }

  private static func isReadableRegularFile(_ url: URL) -> Bool {
    guard url.isFileURL else { return false }
    var isDirectory: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
      && !isDirectory.boolValue
      && FileManager.default.isReadableFile(atPath: url.path)
  }
}

enum LocalMediaParser {
  static func parseQuickTime(
    _ raw: String,
    now: Date = Date()
  ) -> Track? {
    guard !raw.isEmpty else { return nil }
    let fields = raw.components(separatedBy: "\u{1f}")
    guard fields.count == 6 else { return nil }
    let fileURL = LocalMediaFile.fileURL(fromPathOrURL: fields[1])
    let title = LocalMediaFile.cleanTitle(
      fields[0], fileURL: fileURL, playerName: Player.quickTime.rawValue)
    guard !title.isEmpty else { return nil }
    let playing = fields[2].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "true"
    let position = parseNumber(fields[3]) ?? 0
    let duration = parseNumber(fields[4]) ?? 0
    let rateValue = parseNumber(fields[5])
    let playbackRate =
      rateValue.flatMap { (0...16).contains($0) ? $0 : nil } ?? (playing ? 1.0 : 0.0)
    let folderArtist = fileURL.map { $0.deletingLastPathComponent().lastPathComponent }
      .flatMap { $0.isEmpty ? nil : $0 }
    return Track(
      title: title,
      artist: folderArtist ?? Player.quickTime.rawValue,
      album: "",
      player: .quickTime,
      playing: playing,
      position: min(604_800, max(0, position)),
      duration: min(604_800, max(0, duration)),
      artworkReference: fileURL?.absoluteString ?? "",
      sampledAt: now,
      sourceURL: fileURL,
      siteName: Player.quickTime.rawValue,
      playbackRate: playbackRate
    )
  }

  static func parseVLC(
    _ raw: String,
    now: Date = Date()
  ) -> Track? {
    guard !raw.isEmpty else { return nil }
    let fields = raw.components(separatedBy: "\u{1f}")
    guard fields.count == 5 else { return nil }
    let fileURL = LocalMediaFile.fileURL(fromPathOrURL: fields[1])
    let title = LocalMediaFile.cleanTitle(
      fields[0], fileURL: fileURL, playerName: Player.vlc.rawValue)
    guard !title.isEmpty else { return nil }
    let playing = fields[2].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "true"
    let position = parseNumber(fields[3]) ?? 0
    let duration = parseNumber(fields[4]) ?? 0
    return Track(
      title: title,
      artist: Player.vlc.rawValue,
      album: "",
      player: .vlc,
      playing: playing,
      position: min(604_800, max(0, position)),
      duration: min(604_800, max(0, duration)),
      artworkReference: fileURL?.absoluteString ?? "",
      sampledAt: now,
      sourceURL: fileURL,
      siteName: Player.vlc.rawValue,
      playbackRate: playing ? 1 : 0
    )
  }

  static func trackForAudioPlayer(
    player: Player,
    audioActive: Bool,
    windowTitle: String?,
    documentURL: URL?,
    duration: Double = 0,
    hint: Track?,
    now: Date = Date()
  ) -> Track? {
    let rawTitle = windowTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let resolvedTitle = LocalMediaFile.cleanTitle(
      rawTitle, fileURL: documentURL, playerName: player.rawValue)
    let fallbackTitle =
      hint.map { LocalMediaFile.cleanTitle($0.title, fileURL: $0.sourceURL) } ?? ""
    let title: String
    if !resolvedTitle.isEmpty, resolvedTitle != player.rawValue {
      title = resolvedTitle
    } else if !fallbackTitle.isEmpty, fallbackTitle != player.rawValue {
      title = fallbackTitle
    } else if audioActive {
      title = player.rawValue
    } else {
      return nil
    }

    let sourceURL = documentURL ?? (title == fallbackTitle ? hint?.sourceURL : nil)
    let resolvedDuration =
      duration > 0 ? duration : (title == fallbackTitle ? (hint?.duration ?? 0) : 0)
    let isSameTrack =
      hint?.player == player && (hint?.title == title || hint?.title == player.rawValue)
    let position: Double
    if isSameTrack, let hint {
      position = hint.elapsed(at: now)
    } else {
      position = 0
    }

    if !audioActive {
      let hasLocalMediaDocument = documentURL.map(LocalMediaFile.isMediaFileURL) ?? false
      guard isSameTrack || hasLocalMediaDocument else { return nil }
      if rawTitle == player.rawValue, documentURL == nil, hint == nil { return nil }
    }

    return Track(
      title: title,
      artist: player.rawValue,
      album: "",
      player: player,
      playing: audioActive,
      position: min(604_800, max(0, position)),
      duration: min(604_800, max(0, resolvedDuration)),
      artworkReference: sourceURL?.absoluteString ?? "",
      sampledAt: now,
      sourceURL: sourceURL,
      siteName: "Local Player",
      playbackRate: audioActive ? 1 : 0
    )
  }

  private static func parseNumber(_ raw: String) -> Double? {
    let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: ",", with: ".")
    guard let value = Double(cleaned), value.isFinite else { return nil }
    return value
  }
}

enum LocalWindowInspector {
  @MainActor
  static func readWindowMetadata(bundleIdentifier: String) -> (title: String?, documentURL: URL?) {
    guard AXIsProcessTrusted(),
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        .first(where: { !$0.isTerminated })
    else { return (nil, nil) }

    let axApp = AXUIElementCreateApplication(app.processIdentifier)
    var candidateWindow =
      copyWindow(axApp, kAXFocusedWindowAttribute)
      ?? copyWindow(axApp, kAXMainWindowAttribute)
    if candidateWindow == nil,
      let list = copyAttribute(axApp, kAXWindowsAttribute) as? [AXUIElement]
    {
      candidateWindow = list.first
    }
    guard let window = candidateWindow else { return (nil, nil) }
    let title = copyAttribute(window, kAXTitleAttribute) as? String
    let docRaw = copyAttribute(window, kAXDocumentAttribute) as? String
    let docURL = docRaw.flatMap(LocalMediaFile.fileURL(fromPathOrURL:))
    return (title, docURL)
  }

  private static func copyWindow(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
    guard let value = copyAttribute(element, attribute),
      CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return nil }
    return (value as! AXUIElement)
  }

  private static func copyAttribute(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    return status == .success ? value : nil
  }
}
