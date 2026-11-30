import AVFoundation
import AppKit
import ImageIO
import Observation
import PDFKit
import UniformTypeIdentifiers

enum OutputFormat: String, Identifiable, Sendable {
  case png = "PNG"
  case jpeg = "JPEG"
  case heic = "HEIC"
  case pdf = "PDF"
  case text = "TXT"
  case mp4 = "MP4"
  case m4a = "M4A"

  var id: Self { self }

  var contentType: UTType {
    switch self {
    case .png: .png
    case .jpeg: .jpeg
    case .heic: .heic
    case .pdf: .pdf
    case .text: .plainText
    case .mp4: .mpeg4Movie
    case .m4a: .mpeg4Audio
    }
  }

  static func available(for url: URL) -> [Self] {
    switch url.pathExtension.lowercased() {
    case "txt", "text", "md", "markdown": return [.pdf]
    case "pdf": return [.text]
    default: break
    }
    if let type = UTType(filenameExtension: url.pathExtension) {
      if type.conforms(to: .image) { return [.png, .jpeg, .heic, .pdf] }
      if type.conforms(to: .pdf) { return [.text] }
      if type.conforms(to: .movie) { return [.mp4, .m4a] }
      if type.conforms(to: .audio) { return [.m4a] }
      if type.conforms(to: .text) { return [.pdf] }
    }
    return []
  }
}

enum FileConversion {
  enum Error: LocalizedError {
    case invalidSource, unsupported, emptyText, sameFile

    var errorDescription: String? {
      switch self {
      case .invalidSource: "The source file is missing or cannot be read."
      case .unsupported: "This file cannot be converted to the selected format."
      case .emptyText: "The PDF has no selectable text."
      case .sameFile: "Choose an output path different from the source file."
      }
    }
  }

  static func convert(_ input: URL, to output: URL, format: OutputFormat) async throws {
    let manager = FileManager.default
    let source = input.resolvingSymlinksInPath().standardizedFileURL
    let destination = output.resolvingSymlinksInPath().standardizedFileURL
    guard source != destination else { throw Error.sameFile }
    guard input.isFileURL, output.isFileURL, manager.isReadableFile(atPath: input.path) else {
      throw Error.invalidSource
    }
    guard OutputFormat.available(for: input).contains(format) else { throw Error.unsupported }

    let folder = output.deletingLastPathComponent().appendingPathComponent(
      ".arclet-\(UUID().uuidString)", isDirectory: true
    )
    try manager.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? manager.removeItem(at: folder) }
    let staged = folder.appendingPathComponent(output.lastPathComponent)

    switch format {
    case .png, .jpeg, .heic:
      guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
        let destination = CGImageDestinationCreateWithURL(
          staged as CFURL, format.contentType.identifier as CFString, 1, nil
        )
      else { throw Error.unsupported }
      let options = [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
      CGImageDestinationAddImageFromSource(destination, source, 0, options)
      guard CGImageDestinationFinalize(destination) else { throw Error.unsupported }
    case .text:
      guard let pdf = PDFDocument(url: input) else { throw Error.invalidSource }
      guard let content = pdf.string,
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else {
        throw Error.emptyText
      }
      try content.write(to: staged, atomically: true, encoding: .utf8)
    case .pdf:
      let type = UTType(filenameExtension: input.pathExtension)
      if type?.conforms(to: .image) == true {
        try await writeImagePDF(input, to: staged)
      } else {
        try writeTextPDF(input, to: staged)
      }
    case .mp4, .m4a:
      let asset = AVURLAsset(url: input)
      let preset = format == .mp4 ? AVAssetExportPresetHighestQuality : AVAssetExportPresetAppleM4A
      guard let exporter = AVAssetExportSession(asset: asset, presetName: preset) else {
        throw Error.unsupported
      }
      try await exporter.export(to: staged, as: format == .mp4 ? .mp4 : .m4a)
    }

    try Task.checkCancellation()
    if manager.fileExists(atPath: output.path) {
      _ = try manager.replaceItemAt(output, withItemAt: staged)
    } else {
      try manager.moveItem(at: staged, to: output)
    }
  }

  @MainActor
  private static func writeImagePDF(_ source: URL, to destination: URL) throws {
    guard let image = NSImage(contentsOf: source), let page = PDFPage(image: image) else {
      throw Error.invalidSource
    }
    let document = PDFDocument()
    document.insert(page, at: 0)
    guard document.write(to: destination) else { throw Error.unsupported }
  }

  private static func writeTextPDF(_ source: URL, to destination: URL) throws {
    let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard (1...5_000_000).contains(size) else { throw Error.invalidSource }
    let data = try Data(contentsOf: source)
    guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
    else {
      throw Error.invalidSource
    }
    var page = CGRect(x: 0, y: 0, width: 612, height: 792)
    let bytes = NSMutableData()
    guard let consumer = CGDataConsumer(data: bytes),
      let pdf = CGContext(consumer: consumer, mediaBox: &page, nil)
    else { throw Error.unsupported }
    let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
    let attributed = NSAttributedString(
      string: text,
      attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font
      ])
    let framesetter = CTFramesetterCreateWithAttributedString(attributed)
    let path = CGPath(rect: page.insetBy(dx: 48, dy: 48), transform: nil)
    var index = 0
    while index < attributed.length {
      let frame = CTFramesetterCreateFrame(
        framesetter, CFRange(location: index, length: 0), path, nil)
      let range = CTFrameGetVisibleStringRange(frame)
      guard range.length > 0 else {
        pdf.closePDF()
        throw Error.unsupported
      }
      pdf.beginPDFPage(nil)
      CTFrameDraw(frame, pdf)
      pdf.endPDFPage()
      index += range.length
    }
    pdf.closePDF()
    try (bytes as Data).write(to: destination, options: .atomic)
  }
}

@MainActor
@Observable
final class ConversionController {
  var source: URL?
  var running = false
  var result: URL?
  var message: String?
  private var task: Task<Void, Never>?

  func choose() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image, .movie, .audio, .pdf, .text]
    FileDialog.show(panel) { [weak self] response in
      if response == .OK, let url = panel.url { self?.select(url) }
    }
  }

  func select(_ url: URL) {
    guard !running else { return }
    source = url
    result = nil
    message = OutputFormat.available(for: url).isEmpty ? "This file format is unsupported." : nil
  }

  func start(_ format: OutputFormat) {
    guard !running, let source else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [format.contentType]
    panel.nameFieldStringValue = source.deletingPathExtension().lastPathComponent
    if source.pathExtension.lowercased() == format.contentType.preferredFilenameExtension {
      panel.nameFieldStringValue += " converted"
    }
    FileDialog.show(panel) { [weak self] response in
      guard response == .OK, let target = panel.url, self?.source == source else { return }
      self?.convert(source, to: target, format: format)
    }
  }

  private func convert(_ source: URL, to target: URL, format: OutputFormat) {
    guard !running else { return }
    running = true
    result = nil
    message = nil
    task = Task {
      defer {
        running = false
        task = nil
      }
      do {
        try await FileConversion.convert(source, to: target, format: format)
        result = target
      } catch is CancellationError {
        message = "Conversion canceled."
      } catch {
        message =
          (error as? FileConversion.Error)?.errorDescription
          ?? "The file could not be converted or saved."
      }
    }
  }

  func cancel() { task?.cancel() }
}
