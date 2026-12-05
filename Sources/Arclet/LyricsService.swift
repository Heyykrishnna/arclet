import AppKit
import CryptoKit
import Observation
import UniformTypeIdentifiers

enum LyricsSource: String, Equatable, Sendable {
  case catalog = "LRCLIB"
  case player = "Apple Music"
  case imported = "Imported"
}

enum LyricsState: Equatable, Sendable {
  case idle
  case loading
  case synced([LyricLine], LyricsSource)
  case plain(String, LyricsSource)
  case instrumental
  case unavailable
  case offline
}

struct LyricsTrack: Equatable, Sendable {
  let title: String
  let artist: String
  let album: String
  let duration: Double

  init(title: String, artist: String, album: String, duration: Double) {
    self.title = title
    self.artist = artist
    self.album = album
    self.duration = duration
  }

  init(_ track: Track) {
    self.init(
      title: track.title, artist: track.artist, album: track.album, duration: track.duration)
  }

  var canLookUp: Bool {
    !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

actor LyricsCatalog {
  private struct Record: Decodable {
    let trackName: String
    let artistName: String
    let albumName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?

    var state: LyricsState {
      if let syncedLyrics {
        let lines = Lyrics.parse(syncedLyrics)
        if !lines.isEmpty { return .synced(lines, .catalog) }
      }
      if instrumental == true { return .instrumental }
      if let plainLyrics, !plainLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return .plain(plainLyrics, .catalog)
      }
      return .unavailable
    }

    func matches(_ track: LyricsTrack, requireDuration: Bool) -> Bool {
      guard LyricsCatalog.normalized(trackName) == LyricsCatalog.normalized(track.title),
        LyricsCatalog.normalized(artistName) == LyricsCatalog.normalized(track.artist)
      else { return false }
      if let duration, duration > 0, track.duration > 0 {
        return abs(track.duration - duration) <= 2.25
      }
      return !requireDuration
    }

    func sameAlbum(_ track: LyricsTrack) -> Bool {
      guard let albumName, !track.album.isEmpty else { return false }
      return LyricsCatalog.normalized(albumName) == LyricsCatalog.normalized(track.album)
    }
  }

  struct Response: Sendable {
    let data: Data
    let status: Int
    var retryAfter: TimeInterval? = nil
  }

  enum CatalogError: Error, Equatable {
    case throttled
  }

  typealias Transport = @Sendable (URLRequest) async throws -> Response
  private let transport: Transport
  private let clock = ContinuousClock()
  private var nextRequest: ContinuousClock.Instant?
  private var blockedUntil: ContinuousClock.Instant?

  init(transport: @escaping Transport = LyricsCatalog.request) {
    self.transport = transport
  }

  func lookup(_ track: LyricsTrack) async throws -> LyricsState {
    guard track.canLookUp else { return .unavailable }
    let exact: LyricsState
    let data = try await load("get", track: track, includeSignature: true)
    if let data {
      let record = try JSONDecoder().decode(Record.self, from: data)
      exact = record.matches(track, requireDuration: false) ? record.state : .unavailable
    } else {
      exact = .unavailable
    }
    if case .synced = exact { return exact }
    if exact == .instrumental { return exact }

    do {
      guard let data = try await load("search", track: track, includeSignature: false) else {
        return exact
      }
      let records = try JSONDecoder().decode([Record].self, from: data)
        .filter { $0.matches(track, requireDuration: true) }
      let byAlbum = records.filter { $0.sameAlbum(track) }
      let candidates = byAlbum.isEmpty ? records : byAlbum
      let ordered = candidates.sorted {
        abs(($0.duration ?? 0) - track.duration) < abs(($1.duration ?? 0) - track.duration)
      }
      for record in ordered {
        if case .synced = record.state { return record.state }
      }
      if exact != .unavailable { return exact }
      return ordered.lazy.map(\.state).first(where: { $0 != .unavailable }) ?? .unavailable
    } catch {
      if exact != .unavailable, !Task.isCancelled { return exact }
      throw error
    }
  }

  private func load(_ endpoint: String, track: LyricsTrack, includeSignature: Bool) async throws
    -> Data?
  {
    var components = URLComponents()
    components.scheme = "https"
    components.host = "lrclib.net"
    components.path = "/api/" + endpoint
    var query = [
      URLQueryItem(name: "track_name", value: track.title),
      URLQueryItem(name: "artist_name", value: track.artist),
    ]
    if includeSignature && !track.album.isEmpty {
      query.append(URLQueryItem(name: "album_name", value: track.album))
    }
    if includeSignature && (1...3600).contains(track.duration) {
      query.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded()))))
    }
    components.queryItems = query
    if let encoded = components.percentEncodedQuery {
      components.percentEncodedQuery = encoded.replacingOccurrences(of: "+", with: "%2B")
    }
    guard let url = components.url else { throw URLError(.badURL) }
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 7)
    request.setValue("Arclet/1.1 (macOS; local.arclet.workspace)", forHTTPHeaderField: "User-Agent")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    try await waitForRequest()
    let response = try await transport(request)
    if response.status == 429 || response.status == 503,
      let seconds = response.retryAfter ?? (response.status == 429 ? 60 : nil)
    {
      let seconds = min(31_536_000, max(0, seconds))
      let delay = seconds + Double.random(in: 0...min(10, seconds * 0.2))
      blockedUntil = max(blockedUntil ?? clock.now, clock.now.advanced(by: .seconds(delay)))
      throw CatalogError.throttled
    }
    try Task.checkCancellation()
    if response.status == 404 { return nil }
    guard response.status == 200, response.data.count <= 2_000_000 else {
      throw URLError(.badServerResponse)
    }
    return response.data
  }

  private func waitForRequest() async throws {
    while let nextRequest, clock.now < nextRequest {
      if let blockedUntil, clock.now < blockedUntil { throw CatalogError.throttled }
      try await clock.sleep(until: nextRequest)
    }
    if let blockedUntil, clock.now < blockedUntil { throw CatalogError.throttled }
    try Task.checkCancellation()
    nextRequest = clock.now.advanced(by: .milliseconds(300))
  }

  private static func normalized(_ value: String) -> String {
    value.folding(
      options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil
    )
    .filter { $0.isLetter || $0.isNumber }
  }

  private static func request(_ request: URLRequest) async throws -> Response {
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    let header = response.value(forHTTPHeaderField: "Retry-After")
    return Response(data: data, status: response.statusCode, retryAfter: header.flatMap(retryDelay))
  }

  private static func retryDelay(_ header: String) -> TimeInterval? {
    if let value = Double(header), value.isFinite, value >= 0 { return value }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    return formatter.date(from: header).map { max(0, $0.timeIntervalSinceNow) }
  }
}

@MainActor
@Observable
final class LyricsController {
  private let defaults: UserDefaults
  private let catalog: LyricsCatalog
  private var track: Track?
  private var localLyrics: (@Sendable () async -> String?)?
  private var cache: [String: LyricsState] = [:]
  private var cacheOrder: [String] = []
  private var task: Task<Void, Never>?

  private(set) var automatic: Bool
  private(set) var state: LyricsState = .idle
  private(set) var importError: String?
  private(set) var importing = false

  init(defaults: UserDefaults, catalog: LyricsCatalog = LyricsCatalog()) {
    self.defaults = defaults
    self.catalog = catalog
    automatic = defaults.object(forKey: "automaticLyrics") as? Bool ?? true
  }

  func setAutomatic(_ enabled: Bool) {
    guard automatic != enabled else { return }
    automatic = enabled
    defaults.set(enabled, forKey: "automaticLyrics")
    reload()
  }

  @discardableResult
  func select(
    _ track: Track?, localLyrics: (@Sendable () async -> String?)? = nil
  ) -> Task<Void, Never>? {
    self.track = track
    self.localLyrics = localLyrics
    importError = nil
    reload()
    return task
  }

  func retry() { reload(force: true) }

  func chooseFile() {
    guard let track, !importing else { return }
    let dialog = NSOpenPanel()
    dialog.message = "Choose a timestamped .lrc file for \(track.title)."
    dialog.allowedContentTypes = [.plainText, .init(filenameExtension: "lrc") ?? .data]
    FileDialog.show(dialog) { [weak self] response in
      guard response == .OK, let url = dialog.url else { return }
      self?.importFile(url, for: track.signature)
    }
  }

  private enum ImportError: Error {
    case size
    case timestamps
  }

  private func importFile(_ url: URL, for key: String) {
    importing = true
    importError = nil
    let directory = importedDirectory
    let destination = importURL(key)
    Task {
      defer { importing = false }
      do {
        let lines = try await Task.detached(priority: .userInitiated) {
          let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
          guard (1...500_000).contains(size) else { throw ImportError.size }
          let data = try Data(contentsOf: url)
          let raw =
            String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? ""
          let lines = Lyrics.parse(raw)
          guard !lines.isEmpty else { throw ImportError.timestamps }
          try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
          try Data(raw.utf8).write(to: destination, options: .atomic)
          return lines
        }.value
        guard track?.signature == key else { return }
        task?.cancel()
        state = .synced(lines, .imported)
      } catch  where track?.signature != key {
        return
      } catch ImportError.size {
        importError = "Choose a lyrics file under 500 KB."
      } catch ImportError.timestamps {
        importError = "This file has no timestamped LRC lines."
      } catch {
        importError = "Arclet could not save the lyrics file."
      }
    }
  }

  private func reload(force: Bool = false) {
    task?.cancel()
    task = nil
    guard let track else {
      state = .idle
      return
    }
    let key = track.signature
    if let raw = try? String(contentsOf: importURL(key), encoding: .utf8) {
      let lines = Lyrics.parse(raw)
      if !lines.isEmpty {
        state = .synced(lines, .imported)
        return
      }
    }
    let lyricsTrack = LyricsTrack(track)
    if !force && automatic, let stored = cache[key] {
      state = stored
      return
    }
    let useCatalog = (automatic || force) && lyricsTrack.canLookUp
    guard useCatalog || localLyrics != nil else {
      state = .unavailable
      return
    }
    state = .loading
    let local = localLyrics
    task = Task { [weak self] in
      guard let self else { return }
      var result: LyricsState = .unavailable
      if useCatalog {
        do {
          result = try await catalog.lookup(lyricsTrack)
        } catch {
          guard !Task.isCancelled else { return }
          result = .offline
        }
      }
      if result == .unavailable || result == .offline, let raw = await local?() {
        let lines = Lyrics.parse(raw)
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !lines.isEmpty {
          result = .synced(lines, .player)
        } else if !text.isEmpty {
          result = .plain(text, .player)
        }
      }
      guard !Task.isCancelled, self.track?.signature == key else { return }
      state = result
      switch result {
      case .synced, .plain, .instrumental:
        if useCatalog { remember(result, key: key) }
      default:
        break
      }
    }
  }

  private func remember(_ state: LyricsState, key: String) {
    cache[key] = state
    cacheOrder.removeAll { $0 == key }
    cacheOrder.append(key)
    if cacheOrder.count > 30 { cache.removeValue(forKey: cacheOrder.removeFirst()) }
  }

  private var importedDirectory: URL {
    URL.applicationSupportDirectory.appendingPathComponent("Arclet/Lyrics", isDirectory: true)
  }

  private func importURL(_ key: String) -> URL {
    let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
    return importedDirectory.appendingPathComponent(name + ".lrc")
  }
}
