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

