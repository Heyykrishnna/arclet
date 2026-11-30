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

enum FileDrop {
  @MainActor
  static func acceptsActiveDrag() -> Bool {
    NSPasteboard(name: .drag).types?.contains(.fileURL) == true
  }

  @MainActor
  static func accept(
    _ providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void
  ) -> Bool {
    let files = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
      .prefix(150)
      .map(Provider.init)
    guard !files.isEmpty else { return false }
    Task { @MainActor in
      let urls = await withTaskGroup(of: (Int, URL?).self) { group in
        for (index, file) in files.enumerated() {
          group.addTask { (index, await file.load()) }
        }
        var urls = [URL?](repeating: nil, count: files.count)
        for await (index, url) in group { urls[index] = url }
        return urls.compactMap { $0 }
      }
      completion(urls)
    }
    return true
  }

  private struct Provider: @unchecked Sendable {
    private let provider: NSItemProvider

    init(_ provider: NSItemProvider) { self.provider = provider }

    func load() async -> URL? {
      await withCheckedContinuation { continuation in
        _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) {
          data, _ in
          continuation.resume(
            returning:
              data
              .flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
              .flatMap { $0.isFileURL ? $0 : nil })
        }
      }
    }
  }
}
