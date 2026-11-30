import AppKit
import UniformTypeIdentifiers

enum FileDropTarget: Equatable {
  case store
  case convert

  func conversionSource(from urls: [URL]) throws -> URL {
    guard urls.count == 1, let url = urls.first else { throw FileDropError.singleFile }
    var isDirectory: ObjCBool = false
    guard url.isFileURL,
      FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
      !isDirectory.boolValue, !OutputFormat.available(for: url).isEmpty
    else { throw FileDropError.unsupported }
    return url
  }
}

enum FileDropError: LocalizedError {
  case singleFile
  case unsupported

  var errorDescription: String? {
    switch self {
    case .singleFile: "Drop one file at a time to convert it."
    case .unsupported: "That file cannot be converted. Drop it on Store to keep it."
    }
  }
}

