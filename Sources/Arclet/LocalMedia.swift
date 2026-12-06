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

