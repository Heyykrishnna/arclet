import AppKit
import Observation

enum Player: String, CaseIterable, Identifiable, Sendable {
  case music = "Apple Music"
  case spotify = "Spotify"
  case tv = "Apple TV"
  case quickTime = "QuickTime Player"
  case vlc = "VLC"
  case iina = "IINA"
  case potPlayer = "PotPlayerX"
  case infuse = "Infuse"
  case elmedia = "Elmedia Player"
  case mpv = "mpv"
  case chrome = "Google Chrome"
  case safari = "Safari"
  case arc = "Arc"
  case brave = "Brave"
  case edge = "Microsoft Edge"

  var id: String {
    switch self {
    case .music: "com.apple.Music"
    case .spotify: "com.spotify.client"
    case .tv: "com.apple.TV"
    case .quickTime: "com.apple.QuickTimePlayerX"
    case .vlc: "org.videolan.vlc"
    case .iina: "com.colliderli.iina"
    case .potPlayer: "com.mac.utility.video.player.PotPlayerX"
    case .infuse: "com.firecore.infuse"
    case .elmedia: "com.eltima.elmediaplayer"
    case .mpv: "io.mpv"
    case .chrome: "com.google.Chrome"
    case .safari: "com.apple.Safari"
    case .arc: "company.thebrowser.Browser"
    case .brave: "com.brave.Browser"
    case .edge: "com.microsoft.edgemac"
    }
  }

  var isBrowser: Bool {
    switch self {
    case .chrome, .safari, .arc, .brave, .edge: true
    default: false
    }
  }

  var isLocalPlayer: Bool {
    switch self {
    case .tv, .quickTime, .vlc, .iina, .potPlayer, .infuse, .elmedia, .mpv: true
    default: false
    }
  }

  var isPrimaryMusicPlayer: Bool {
    self == .music || self == .spotify
  }

  var supportsTransportCommands: Bool {
    switch self {
    case .iina, .potPlayer, .infuse, .elmedia, .mpv: false
    default: true
    }
  }

  var appName: String {
    switch self {
    case .tv: "TV"
    case .brave: "Brave Browser"
    default: rawValue
    }
  }

  var icon: String {
    switch self {
    case .music: "music.note"
    case .spotify: "waveform"
    case .tv: "tv"
    case .quickTime: "play.rectangle.fill"
    case .vlc: "play.rectangle"
    case .iina, .mpv: "film"
    case .potPlayer: "film.stack"
    case .infuse: "play.tv"
    case .elmedia: "play.square"
    case .safari: "safari"
    case .chrome, .arc, .brave, .edge: "globe"
    }
  }

  var scriptTarget: String {
    switch self {
    case .music: #""/System/Applications/Music.app""#
    case .spotify: #"id "com.spotify.client""#
    case .tv: #"id "com.apple.TV""#
    case .quickTime: #"id "com.apple.QuickTimePlayerX""#
    case .vlc: #"id "org.videolan.vlc""#
    case .chrome, .safari, .arc, .brave, .edge: #""\#(appName)""#
    case .iina, .potPlayer, .infuse, .elmedia, .mpv: #"id "\#(id)""#
    }
  }

  var artworkProperty: String {
    self == .spotify ? "artwork url of current track" : "persistent ID of current track"
  }
}

struct Track: Equatable, Sendable {
  let title: String
  let artist: String
  let album: String
  let player: Player
  let playing: Bool
  let position: Double
  let duration: Double
  let artworkReference: String
  let sampledAt: Date
  var sourceURL: URL? = nil
  var faviconURL: URL? = nil
  var siteName: String? = nil
  var tabWindowIndex: Int? = nil
  var tabIndex: Int? = nil
  var playbackRate: Double? = 1
  var needsBrowserSetup = false

  var signature: String {
    var parts = [player.id, artist, title, album]
    if let sourceURL { parts.append(sourceURL.absoluteString) }
    return parts.joined(separator: "\u{1f}")
  }

  func seeking(to requested: Double, at date: Date) -> Track {
    let seconds = requested.isFinite ? max(0, requested) : position
    return sampled(playing: playing, position: seconds, at: date)
  }

  func settingPlayback(_ playing: Bool, at date: Date = Date()) -> Track {
    sampled(playing: playing, position: elapsed(at: date), at: date)
  }

  func sampled(playing: Bool, position: Double, at date: Date) -> Track {
    Track(
      title: title, artist: artist, album: album, player: player, playing: playing,
      position: duration > 0 ? min(duration, position) : position,
      duration: duration, artworkReference: artworkReference, sampledAt: date,
      sourceURL: sourceURL, faviconURL: faviconURL, siteName: siteName,
      tabWindowIndex: tabWindowIndex, tabIndex: tabIndex, playbackRate: playbackRate,
      needsBrowserSetup: needsBrowserSetup)
  }

  func elapsed(at date: Date) -> Double {
    let delta = playing ? max(0, date.timeIntervalSince(sampledAt)) : 0
    let elapsed = position + delta * (playbackRate ?? 0)
    return duration > 0 ? min(duration, elapsed) : elapsed
  }

  func stabilizingClock(from previous: Track?) -> Track {
    guard let previous, playing, previous.playing, !needsBrowserSetup, !previous.needsBrowserSetup,
      let rate = playbackRate, rate.isFinite, rate > 0, previous.playbackRate == rate,
      signature == previous.signature, duration == previous.duration,
      tabWindowIndex == previous.tabWindowIndex, tabIndex == previous.tabIndex,
      sampledAt >= previous.sampledAt, abs(position - previous.elapsed(at: sampledAt)) <= 0.12
    else { return self }
    return sampled(playing: true, position: previous.position, at: previous.sampledAt)
  }
}

enum MediaAction: Equatable, Sendable {
  case previous, next
  case setPlaying(Bool)
  case seek(Double)

  var script: String {
    switch self {
    case .previous: "previous track"
    case .setPlaying(let playing): playing ? "play" : "pause"
    case .next: "next track"
    case .seek(let time): "set player position to \(max(0, time.isFinite ? time : 0))"
    }
  }
}

struct PlaybackSample: Sendable {
  let playing: Bool
  let position: Double?
  let date: Date

  static func parse(_ raw: String, at date: Date = Date()) -> Self? {
    let fields = raw.components(separatedBy: "\u{1f}")
    guard fields.count == 2, ["playing", "paused", "stopped"].contains(fields[0]) else {
      return nil
    }
    let position = Double(fields[1].replacingOccurrences(of: ",", with: "."))
      .flatMap { $0.isFinite ? max(0, $0) : nil }
    return Self(playing: fields[0] == "playing", position: position, date: date)
  }
}

struct ScriptFailure: Error, Sendable {
  var permissionDenied: Bool
  var javascriptDisabled = false
  var sourceChanged = false
  var mediaUnavailable = false

  static func fromDiagnostic(_ message: String) -> Self {
    let diagnostic = message.trimmingCharacters(in: .whitespacesAndNewlines)
    let denied = diagnostic.hasSuffix("(-1743)")
    return Self(
      permissionDenied: denied,
      javascriptDisabled: !denied
        && (diagnostic.localizedCaseInsensitiveContains(
          "Executing JavaScript through AppleScript is turned off")
          || diagnostic.localizedCaseInsensitiveContains("To use 'do JavaScript', you must enable")
          || diagnostic.localizedCaseInsensitiveContains(
            "enable 'Allow JavaScript from Apple Events'")),
      sourceChanged: diagnostic.hasSuffix("(-1728)"))
  }
}

struct BrowserJSMetadata: Equatable, Sendable {
  let title: String
  let artist: String
  let album: String
  let playing: Bool
  let position: Double
  let duration: Double
  let artworkURL: URL?
  let faviconURL: URL?
  let playbackRate: Double?

  static func parse(_ raw: String) -> BrowserJSMetadata? {
    guard !raw.isEmpty else { return nil }
    let fields = raw.components(separatedBy: "\u{1f}")
    guard fields.count == 8 || fields.count == 9 else { return nil }
    let title = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else { return nil }
    let position = Double(fields[4].replacingOccurrences(of: ",", with: ".")) ?? 0
    let duration = Double(fields[5].replacingOccurrences(of: ",", with: ".")) ?? 0
    let rate = fields.count == 9 ? Double(fields[8]) : 1
    return BrowserJSMetadata(
      title: title,
      artist: fields[1].trimmingCharacters(in: .whitespacesAndNewlines),
      album: fields[2].trimmingCharacters(in: .whitespacesAndNewlines),
      playing: fields[3] == "1",
      position: min(604_800, max(0, position.isFinite ? position : 0)),
      duration: min(604_800, max(0, duration.isFinite ? duration : 0)),
      artworkURL: URL(string: fields[6].trimmingCharacters(in: .whitespacesAndNewlines)),
      faviconURL: URL(string: fields[7].trimmingCharacters(in: .whitespacesAndNewlines)),
      playbackRate: rate.flatMap { (0...16).contains($0) ? $0 : nil }
    )
  }
}

enum BrowserMediaSite {
  private struct SiteRule {
    let hostSuffix: String
    let name: String
    let titleSuffixes: [String]
    let watchPathPrefixes: [String]
  }

  private static let rules: [SiteRule] = [
    SiteRule(
      hostSuffix: "music.youtube.com", name: "YouTube Music",
      titleSuffixes: [" - YouTube Music"], watchPathPrefixes: ["/watch"]),
    SiteRule(
      hostSuffix: "youtube.com", name: "YouTube",
      titleSuffixes: [" - YouTube"], watchPathPrefixes: ["/watch", "/shorts/", "/live/"]),
    SiteRule(
      hostSuffix: "youtu.be", name: "YouTube",
      titleSuffixes: [" - YouTube"], watchPathPrefixes: ["/"]),
    SiteRule(
      hostSuffix: "open.spotify.com", name: "Spotify",
      titleSuffixes: [" | Spotify", " - song and lyrics by ", " - Spotify"],
      watchPathPrefixes: ["/track/", "/episode/", "/album/", "/playlist/", "/show/"]),
    SiteRule(
      hostSuffix: "soundcloud.com", name: "SoundCloud",
      titleSuffixes: [" | Listen online for free on SoundCloud", " on SoundCloud"],
      watchPathPrefixes: ["/"]),
    SiteRule(
      hostSuffix: "music.apple.com", name: "Apple Music",
      titleSuffixes: [" - Apple Music", " — Apple Music"],
      watchPathPrefixes: ["/album/", "/song/", "/playlist/", "/station/"]),
    SiteRule(
      hostSuffix: "twitch.tv", name: "Twitch",
      titleSuffixes: [" - Twitch"], watchPathPrefixes: ["/"]),
    SiteRule(
      hostSuffix: "vimeo.com", name: "Vimeo",
      titleSuffixes: [" on Vimeo"], watchPathPrefixes: ["/"]),
    SiteRule(
      hostSuffix: "netflix.com", name: "Netflix",
      titleSuffixes: [" - Netflix"], watchPathPrefixes: ["/watch/"]),
    SiteRule(
      hostSuffix: "bandcamp.com", name: "Bandcamp",
      titleSuffixes: [" | Bandcamp"], watchPathPrefixes: ["/track/", "/album/"]),
    SiteRule(
      hostSuffix: "tidal.com", name: "TIDAL",
      titleSuffixes: [" - TIDAL"], watchPathPrefixes: ["/browse/", "/track/", "/album/"]),
    SiteRule(
      hostSuffix: "deezer.com", name: "Deezer",
      titleSuffixes: [" - Deezer"], watchPathPrefixes: ["/track/", "/album/", "/playlist/"]),
    SiteRule(
      hostSuffix: "mixcloud.com", name: "Mixcloud",
      titleSuffixes: [" | Mixcloud"], watchPathPrefixes: ["/"]),
    SiteRule(
      hostSuffix: "kick.com", name: "Kick",
      titleSuffixes: [" - Kick"], watchPathPrefixes: ["/"]),
    SiteRule(
      hostSuffix: "podcasts.apple.com", name: "Apple Podcasts",
      titleSuffixes: [" - Apple Podcasts"], watchPathPrefixes: ["/podcast/"]),
    SiteRule(
      hostSuffix: "overcast.fm", name: "Overcast",
      titleSuffixes: [" — Overcast"], watchPathPrefixes: ["/+"]),
    SiteRule(
      hostSuffix: "pocketcasts.com", name: "Pocket Casts",
      titleSuffixes: [" - Pocket Casts"], watchPathPrefixes: ["/"]),
    SiteRule(
      hostSuffix: "bilibili.com", name: "Bilibili",
      titleSuffixes: ["_哔哩哔哩_bilibili", " - Bilibili"],
      watchPathPrefixes: ["/video/"]),
    SiteRule(
      hostSuffix: "udemy.com", name: "Udemy",
      titleSuffixes: [" | Udemy"], watchPathPrefixes: ["/course/"]),
    SiteRule(
      hostSuffix: "coursera.org", name: "Coursera",
      titleSuffixes: [" | Coursera"], watchPathPrefixes: ["/learn/"]),
  ]

  static func isSupportedWebURL(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
      let host = url.host?.lowercased(), !host.isEmpty
    else { return false }
    return true
  }

  static func isSupportedBrowserURL(_ url: URL) -> Bool {
    isSupportedWebURL(url) || (url.isFileURL && !url.path.isEmpty)
  }

  static func isKnownMediaPage(url: URL) -> Bool {
    if url.isFileURL { return LocalMediaFile.isMediaFileURL(url) }
    guard isSupportedWebURL(url), let host = url.host?.lowercased() else { return false }
    guard let rule = matchingRule(for: host) else { return false }
    if rule.hostSuffix == "youtube.com" {
      let path = url.path.lowercased()
      return rule.watchPathPrefixes.contains { path.hasPrefix($0) }
    }
    return true
  }

  static func siteName(for url: URL) -> String {
    if url.isFileURL { return "Local File" }
    guard let host = url.host?.lowercased() else { return "Web" }
    if let rule = matchingRule(for: host) { return rule.name }
    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
  }

  static func youTubeVideoID(from url: URL) -> String? {
    guard let host = url.host?.lowercased() else { return nil }
    if host == "youtu.be" || host.hasSuffix(".youtu.be") {
      let id = url.pathComponents.dropFirst().first ?? ""
      return isValidYouTubeID(id) ? id : nil
    }
    guard host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
    if let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
      let v = query.first(where: { $0.name == "v" })?.value, isValidYouTubeID(v)
    {
      return v
    }
    let parts = url.pathComponents
    if let marker = parts.firstIndex(where: { $0 == "shorts" || $0 == "live" || $0 == "embed" }),
      parts.indices.contains(marker + 1), isValidYouTubeID(parts[marker + 1])
    {
      return parts[marker + 1]
    }
    return nil
  }

  static func artworkURL(for url: URL, jsArtwork: URL?) -> URL? {
    if let jsArtwork, isAllowedMediaURL(jsArtwork) { return jsArtwork }
    if url.isFileURL, LocalMediaFile.isMediaFileURL(url) { return url }
    if let id = youTubeVideoID(from: url) {
      return URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
    }
    return nil
  }

  static func cleanTitle(_ rawTitle: String, url: URL) -> String {
    var title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    if url.isFileURL {
      return LocalMediaFile.cleanTitle(title, fileURL: url)
    }
    if title.hasPrefix("("), let closing = title.firstIndex(of: ")") {
      let badge = title[title.index(after: title.startIndex)..<closing]
      if badge.allSatisfy(\.isNumber) {
        title = title[title.index(after: closing)...].trimmingCharacters(in: .whitespaces)
      }
    }
    if let host = url.host?.lowercased(), let rule = matchingRule(for: host) {
      for suffix in rule.titleSuffixes where title.hasSuffix(suffix) {
        let trimmed = String(title.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { return trimmed }
      }
    }
    return title
  }

  static func buildTrack(
    rawTitle: String,
    url: URL,
    player: Player,
    jsMetadata: BrowserJSMetadata?,
    audioActive: Bool,
    windowIndex: Int?,
    tabIndex: Int?,
    now: Date = Date(),
    retainPaused: Bool = false
  ) -> Track? {
    guard isSupportedBrowserURL(url) else { return nil }
    let knownMedia = isKnownMediaPage(url: url)
    let playing = jsMetadata?.playing ?? audioActive
    guard playing || knownMedia || retainPaused && jsMetadata?.playbackRate != nil else {
      return nil
    }

    let site = siteName(for: url)
    let cleaned = cleanTitle(jsMetadata?.title ?? rawTitle, url: url)
    guard !cleaned.isEmpty else { return nil }

    let artistText =
      jsMetadata?.artist.isEmpty == false ? jsMetadata?.artist ?? site : site
    let albumText = jsMetadata?.album ?? ""
    let artwork = artworkURL(for: url, jsArtwork: jsMetadata?.artworkURL)
    let favicon = FaviconResolver.candidates(for: url, explicit: jsMetadata?.faviconURL).first

    return Track(
      title: cleaned,
      artist: artistText,
      album: albumText,
      player: player,
      playing: playing,
      position: jsMetadata?.position ?? 0,
      duration: jsMetadata?.duration ?? 0,
      artworkReference: artwork?.absoluteString ?? "",
      sampledAt: now,
      sourceURL: url,
      faviconURL: favicon,
      siteName: site,
      tabWindowIndex: windowIndex,
      tabIndex: tabIndex, playbackRate: jsMetadata?.playbackRate
    )
  }

  static func isAllowedMediaURL(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased(), scheme == "https",
      let host = url.host?.lowercased(), !host.isEmpty
    else { return false }
    if host == "localhost" || host.hasSuffix(".local") || host == "127.0.0.1"
      || host == "::1" || host.hasPrefix("10.") || host.hasPrefix("192.168.")
    {
      return false
    }
    return true
  }

  private static func matchingRule(for host: String) -> SiteRule? {
    rules.first { host == $0.hostSuffix || host.hasSuffix("." + $0.hostSuffix) }
  }

  private static func isValidYouTubeID(_ id: String) -> Bool {
    id.count == 11
      && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
  }
}

enum FaviconResolver {
  static func candidates(for pageURL: URL, explicit: URL? = nil) -> [URL] {
    var urls: [URL] = []
    if let explicit, BrowserMediaSite.isAllowedMediaURL(explicit) {
      urls.append(explicit)
    }
    guard let host = pageURL.host?.lowercased(), !host.isEmpty else { return urls }
    if let direct = URL(string: "https://\(host)/favicon.ico"),
      BrowserMediaSite.isAllowedMediaURL(direct), !urls.contains(direct)
    {
      urls.append(direct)
    }
    if host.hasPrefix("www.") || host.hasPrefix("m.") {
      let stripped = String(host.split(separator: ".", maxSplits: 1).dropFirst().joined())
      if let root = URL(string: "https://\(stripped)/favicon.ico"),
        BrowserMediaSite.isAllowedMediaURL(root), !urls.contains(root)
      {
        urls.append(root)
      }
    }
    if let encodedHost = host.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
      let google = URL(string: "https://www.google.com/s2/favicons?domain=\(encodedHost)&sz=64"),
      !urls.contains(google)
    {
      urls.append(google)
    }
    return urls
  }
}

struct BrowserTabCandidate: Equatable {
  let windowIndex: Int
  let tabIndex: Int
  let active: Bool
  let url: URL
  let title: String
}

enum BrowserTabSelection {
  static func prioritize(
    tabs: [BrowserTabCandidate], audioActive: Bool, retaining track: Track?
  ) -> (retained: BrowserTabCandidate?, knownCount: Int, ordered: [BrowserTabCandidate]) {
    var retainedTab: BrowserTabCandidate?
    if let track, let url = track.sourceURL {
      let matching = tabs.filter { $0.url == url }
      retainedTab =
        matching.first {
          $0.windowIndex == track.tabWindowIndex && $0.tabIndex == track.tabIndex
        } ?? matching.first
    }
    let knownTabs = tabs.filter { BrowserMediaSite.isKnownMediaPage(url: $0.url) }
    var ordered: [BrowserTabCandidate] = []
    func appendUnique(_ candidate: BrowserTabCandidate) {
      guard
        !ordered.contains(where: {
          $0.windowIndex == candidate.windowIndex && $0.tabIndex == candidate.tabIndex
        })
      else { return }
      ordered.append(candidate)
    }

    if let retainedTab {
      appendUnique(retainedTab)
    }
    let sortedKnown = knownTabs.sorted { lhs, rhs in
      if lhs.active != rhs.active { return lhs.active && !rhs.active }
      return lhs.windowIndex < rhs.windowIndex
    }
    for candidate in sortedKnown {
      appendUnique(candidate)
    }
    if audioActive {
      let activeTabs = tabs.filter(\.active).sorted { $0.windowIndex < $1.windowIndex }
      for candidate in activeTabs {
        appendUnique(candidate)
      }
      if ordered.isEmpty, let firstTab = tabs.first {
        appendUnique(firstTab)
      }
    }
    return (retainedTab, knownTabs.count, ordered)
  }
}

private actor MusicScripts {
  private static let mediaElementJS = """
    const media = [...document.querySelectorAll('video, audio')];
    const a = media.find(e => !e.paused && !e.ended && !e.muted && e.volume > 0)
      || media.find(e => !e.paused && !e.ended)
      || media.find(e => Number.isFinite(e.duration) && e.duration > 0) || media[0];
    """

  private static let inspectJS =
    """
    (() => {
      \(mediaElementJS)
      const ms = navigator.mediaSession?.metadata;
      const title = ms?.title || document.title || '';
      const artist = ms?.artist || '';
      const album = ms?.album || '';
      const art = ms?.artwork?.at(-1)?.src || '';
      const hasAudible = a && !a.paused && !a.ended && ((!a.muted && a.volume > 0) || Boolean(ms));
      const playing = Boolean(hasAudible || navigator.mediaSession?.playbackState === 'playing');
      const hasPosition = a && Number.isFinite(a.currentTime);
      const pos = hasPosition ? a.currentTime : 0;
      const dur = a && Number.isFinite(a.duration) ? a.duration : 0;
      const rate = hasPosition && Number.isFinite(a.playbackRate) ? a.playbackRate : '';
      const icon = document.querySelector('link[rel~="icon"], link[rel="shortcut icon"], link[rel="apple-touch-icon"]')?.href || '';
      return [title, artist, album, playing ? '1' : '0', pos, dur, art, icon, rate].join(String.fromCharCode(31));
    })()
    """

  func metadata(_ player: Player, retaining track: Track? = nil) async throws -> Track? {
    try Task.checkCancellation()
    if player.isBrowser { return try await browserMetadata(player, retaining: track) }
    switch player {
    case .music, .spotify, .tv:
      return try appleTrackMetadata(player)
    case .quickTime:
      return try quickTimeMetadata()
    case .vlc:
      return try vlcMetadata()
    case .iina, .potPlayer, .infuse, .elmedia, .mpv:
      return await audioPlayerMetadata(player, retaining: track)
    case .chrome, .safari, .arc, .brave, .edge:
      return nil
    }
  }

  private func appleTrackMetadata(_ player: Player) throws -> Track? {
    let script = """
      with timeout of 4 seconds
        tell application \(player.scriptTarget)
          if player state is stopped then return ""
          set artistText to ""
          set albumText to ""
          set artText to ""
          try
            set artistText to artist of current track as text
          end try
          try
            set albumText to album of current track as text
          end try
          try
            set artText to \(player.artworkProperty) as text
          end try
          set fieldSeparator to character id 31
          return (name of current track as text) & fieldSeparator & artistText & fieldSeparator & albumText & fieldSeparator & (player state as text) & fieldSeparator & (player position as text) & fieldSeparator & (duration of current track as text) & fieldSeparator & artText
        end tell
      end timeout
      """
    let result = try run(script)
    guard !result.isEmpty else { return nil }
    let fields = result.components(separatedBy: "\u{1f}")
    guard fields.count == 7 else { return nil }
    let position = Double(fields[4].replacingOccurrences(of: ",", with: ".")) ?? 0
    let duration = Double(fields[5].replacingOccurrences(of: ",", with: ".")) ?? 0
    return Track(
      title: fields[0], artist: fields[1], album: fields[2], player: player,
      playing: fields[3] == "playing",
      position: min(604_800, max(0, position.isFinite ? position : 0)),
      duration: min(
        604_800, max(0, duration.isFinite ? duration / (player == .spotify ? 1_000 : 1) : 0)),
      artworkReference: fields[6], sampledAt: Date()
    )
  }

  private func quickTimeMetadata() throws -> Track? {
    let script = """
      with timeout of 4 seconds
        tell application id "com.apple.QuickTimePlayerX"
          if (count of documents) is 0 then return ""
          set chosenDoc to missing value
          repeat with d in documents
            set isPlaying to false
            set docDur to 0
            set docFile to ""
            try
              set isPlaying to playing of d
            end try
            try
              set docDur to duration of d
            end try
            try
              set docFile to POSIX path of (file of d as alias)
            end try
            if isPlaying or docFile is not "" or docDur > 0 then
              set chosenDoc to d
              if isPlaying then exit repeat
            end if
          end repeat
          if chosenDoc is missing value then return ""
          set docName to name of chosenDoc as text
          set docTime to 0
          set docDur to 0
          set docRate to 0
          set isPlaying to false
          set docFile to ""
          try
            set isPlaying to playing of chosenDoc
          end try
          try
            set docTime to current time of chosenDoc
          end try
          try
            set docDur to duration of chosenDoc
          end try
          try
            set docRate to rate of chosenDoc
          end try
          try
            set docFile to POSIX path of (file of chosenDoc as alias)
          end try
          set fieldSeparator to character id 31
          return docName & fieldSeparator & docFile & fieldSeparator & (isPlaying as text) & fieldSeparator & (docTime as text) & fieldSeparator & (docDur as text) & fieldSeparator & (docRate as text)
        end tell
      end timeout
      """
    return LocalMediaParser.parseQuickTime(try run(script))
  }

  private func vlcMetadata() throws -> Track? {
    let script = """
      with timeout of 4 seconds
        tell application id "org.videolan.vlc"
          set itemName to ""
          try
            set itemName to name of current item as text
          end try
          if itemName is "" then return ""
          set itemPath to ""
          try
            set itemPath to path of current item as text
          end try
          set isPlaying to false
          try
            set isPlaying to playing
          end try
          set pos to 0
          try
            set pos to current time
          end try
          set dur to 0
          try
            set dur to duration of current item
          end try
          set fieldSeparator to character id 31
          return itemName & fieldSeparator & itemPath & fieldSeparator & (isPlaying as text) & fieldSeparator & (pos as text) & fieldSeparator & (dur as text)
        end tell
      end timeout
      """
    return LocalMediaParser.parseVLC(try run(script))
  }

  private func audioPlayerMetadata(_ player: Player, retaining track: Track?) async -> Track? {
    let audioActive = await AppAudioInventory.isOutputtingAudio(bundleIdentifier: player.id)
    let windowInfo = await LocalWindowInspector.readWindowMetadata(bundleIdentifier: player.id)
    let documentURL = windowInfo.documentURL
    let duration: Double
    if let documentURL {
      if let hintDuration = track?.sourceURL == documentURL ? track?.duration : nil,
        hintDuration > 0
      {
        duration = hintDuration
      } else {
        duration = await LocalMediaArtwork.duration(for: documentURL)
      }
    } else {
      duration = 0
    }
    return LocalMediaParser.trackForAudioPlayer(
      player: player,
      audioActive: audioActive,
      windowTitle: windowInfo.title,
      documentURL: documentURL,
      duration: duration,
      hint: track
    )
  }

  private func browserMetadata(_ player: Player, retaining track: Track?) async throws -> Track? {
    let audioActive = await AppAudioInventory.isOutputtingAudio(bundleIdentifier: player.id)
    let tabs = try browserTabs(player)
    guard !tabs.isEmpty else { return nil }

    let selection = BrowserTabSelection.prioritize(
      tabs: tabs, audioActive: audioActive, retaining: track)
    let retainedTab = selection.retained
    let knownCount = selection.knownCount
    let candidates = selection.ordered
    guard !candidates.isEmpty else { return nil }

    var retainedFallback: Track?
    var fallbackTrack: Track?
    var inspectionFailure: (any Error)?
    for candidate in candidates.prefix(5) {
      let retaining =
        candidate.windowIndex == retainedTab?.windowIndex
        && candidate.tabIndex == retainedTab?.tabIndex
      let knownMedia = BrowserMediaSite.isKnownMediaPage(url: candidate.url)
      let js: BrowserJSMetadata?
      let needsBrowserSetup: Bool
      do {
        js = try BrowserJSMetadata.parse(
          executeBrowserJavaScript(Self.inspectJS, player: player, tab: candidate))
        needsBrowserSetup = false
      } catch let failure as ScriptFailure where failure.javascriptDisabled {
        js = nil
        needsBrowserSetup = true
      } catch let failure as ScriptFailure where failure.permissionDenied {
        throw failure
      } catch {
        inspectionFailure = error
        continue
      }
      if needsBrowserSetup, retaining, var blockedTrack = track {
        blockedTrack.tabWindowIndex = candidate.windowIndex
        blockedTrack.tabIndex = candidate.tabIndex
        blockedTrack.playbackRate = nil
        blockedTrack.needsBrowserSetup = true
        if audioActive || knownMedia {
          return blockedTrack
        }
      }
      let allowAudioFallback =
        audioActive
        && (retaining
          || (knownMedia && (candidate.active || knownCount == 1))
          || (!needsBrowserSetup && candidate.active)
          || (needsBrowserSetup && knownCount == 0 && retainedTab == nil && candidate.active))
      var built = BrowserMediaSite.buildTrack(
        rawTitle: candidate.title,
        url: candidate.url,
        player: player,
        jsMetadata: js,
        audioActive: allowAudioFallback,
        windowIndex: candidate.windowIndex,
        tabIndex: candidate.tabIndex,
        retainPaused: retaining
      )
      built?.needsBrowserSetup = needsBrowserSetup
      if let built {
        if built.playing { return built }
        if retaining, retainedFallback == nil { retainedFallback = built }
        if fallbackTrack == nil { fallbackTrack = built }
      }
    }
    if let preserved = retainedFallback ?? fallbackTrack { return preserved }
    if let inspectionFailure { throw inspectionFailure }
    return nil
  }

  private func browserTabs(_ player: Player) throws -> [BrowserTabCandidate] {
    let script: String
    if player == .safari {
      script = """
        with timeout of 3 seconds
          tell application "Safari"
            if (count of windows) is 0 then return ""
            set fieldSeparator to character id 31
            set rowSeparator to character id 30
            set rows to {}
            set wCount to count of windows
            repeat with wIdx from 1 to wCount
              set w to window wIdx
              set activeIdx to 0
              try
                set activeIdx to index of current tab of w
              end try
              set tCount to count of tabs of w
              repeat with tIdx from 1 to tCount
                set t to tab tIdx of w
                set tabURL to ""
                set tabTitle to ""
                try
                  set tabURL to URL of t as text
                end try
                try
                  set tabTitle to name of t as text
                end try
                set isActive to "0"
                if tIdx is activeIdx then set isActive to "1"
                if tabURL is not "" then
                  set end of rows to (wIdx as text) & fieldSeparator & (tIdx as text) & fieldSeparator & isActive & fieldSeparator & tabURL & fieldSeparator & tabTitle
                end if
              end repeat
            end repeat
            set AppleScript's text item delimiters to rowSeparator
            set outText to rows as text
            set AppleScript's text item delimiters to ""
            return outText
          end tell
        end timeout
        """
    } else {
      script = """
        with timeout of 3 seconds
          tell application \(player.scriptTarget)
            if (count of windows) is 0 then return ""
            set fieldSeparator to character id 31
            set rowSeparator to character id 30
            set rows to {}
            set wCount to count of windows
            repeat with wIdx from 1 to wCount
              set w to window wIdx
              set activeID to ""
              try
                set activeID to (id of active tab of w) as text
              end try
              set tCount to count of tabs of w
              repeat with tIdx from 1 to tCount
                set t to tab tIdx of w
                set tabURL to ""
                set tabTitle to ""
                set tabID to ""
                try
                  set tabURL to URL of t as text
                end try
                try
                  set tabTitle to title of t as text
                end try
                try
                  set tabID to (id of t) as text
                end try
                set isActive to "0"
                if activeID is not "" and tabID is activeID then set isActive to "1"
                if tabURL is not "" then
                  set end of rows to (wIdx as text) & fieldSeparator & (tIdx as text) & fieldSeparator & isActive & fieldSeparator & tabURL & fieldSeparator & tabTitle
                end if
              end repeat
            end repeat
            set AppleScript's text item delimiters to rowSeparator
            set outText to rows as text
            set AppleScript's text item delimiters to ""
            return outText
          end tell
        end timeout
        """
    }

    let raw = try run(script)
    guard !raw.isEmpty else { return [] }
    return raw.components(separatedBy: "\u{1e}").compactMap { row in
      let cols = row.components(separatedBy: "\u{1f}")
      guard cols.count == 5,
        let wIdx = Int(cols[0]), let tIdx = Int(cols[1]),
        let url = URL(string: cols[3]), BrowserMediaSite.isSupportedBrowserURL(url)
      else { return nil }
      return BrowserTabCandidate(
        windowIndex: wIdx, tabIndex: tIdx, active: cols[2] == "1", url: url, title: cols[4])
    }
  }

  private func executeBrowserJavaScript(_ js: String, player: Player, tab: BrowserTabCandidate)
    throws -> String
  {
    let command =
      player == .safari
      ? "do JavaScript (item 3 of argv) in targetTab"
      : "execute targetTab javascript (item 3 of argv)"
    let script = """
      on run argv
        with timeout of 3 seconds
          tell application \(player.scriptTarget)
            try
              set targetTab to tab (item 2 of argv as integer) of window (item 1 of argv as integer)
              set actualURL to (URL of targetTab) as text
            on error number -1728
              return "stale"
            end try
            considering case
              if actualURL is not (item 4 of argv) then return "stale"
            end considering
            return \(command) as text
          end tell
        end timeout
      end run
      """
    let output = try run(
      script,
      arguments: [String(tab.windowIndex), String(tab.tabIndex), js, tab.url.absoluteString])
    if output == "stale" { throw ScriptFailure(permissionDenied: false, sourceChanged: true) }
    return output
  }

  private func performQuickTime(_ action: MediaAction, track: Track) throws -> PlaybackSample? {
    let targetSelector =
      track.sourceURL.map {
        let escaped = $0.path.replacingOccurrences(of: "\\", with: "\\\\")
          .replacingOccurrences(of: "\"", with: "\\\"")
        return """
          set chosenDoc to front document
          repeat with d in documents
            try
              if (POSIX path of (file of d as alias)) is "\(escaped)" then
                set chosenDoc to d
                exit repeat
              end if
            end try
          end repeat
          """
      } ?? "set chosenDoc to front document"
    let commandBlock: String
    switch action {
    case .setPlaying(let playing):
      let verb = playing ? "play chosenDoc" : "pause chosenDoc"
      commandBlock = """
        if (playing of chosenDoc) is not \(playing) then
          \(verb)
          if (playing of chosenDoc) is not \(playing) then
            delay 0.08
          end if
        end if
        set stateText to "paused"
        if playing of chosenDoc then set stateText to "playing"
        return stateText & (character id 31) & (current time of chosenDoc as text)
        """
    case .seek(let seconds):
      let target = max(0, seconds.isFinite ? seconds : 0)
      commandBlock = "set current time of chosenDoc to \(target)\nreturn \"\""
    case .next, .previous:
      let delta = action == .next ? 15.0 : -15.0
      commandBlock = """
        set nextPos to (current time of chosenDoc) + (\(delta))
        set maxDur to duration of chosenDoc
        if nextPos < 0 then set nextPos to 0
        if maxDur > 0 and nextPos > maxDur then set nextPos to maxDur
        set current time of chosenDoc to nextPos
        return ""
        """
    }
    let output = try run(
      """
      with timeout of 4 seconds
        tell application id "com.apple.QuickTimePlayerX"
          if (count of documents) is 0 then error number -1728
          \(targetSelector)
          \(commandBlock)
        end tell
      end timeout
      """)
    guard case .setPlaying = action else { return nil }
    return try playbackSample(from: output)
  }

  private func performVLC(_ action: MediaAction) throws -> PlaybackSample? {
    let body: String
    switch action {
    case .setPlaying(let playing):
      body = """
        if playing is not \(playing) then
          play
          if playing is not \(playing) then
            delay 0.08
          end if
        end if
        set stateText to "paused"
        if playing then set stateText to "playing"
        return stateText & (character id 31) & (current time as text)
        """
    case .seek(let seconds):
      body = "set current time to \(max(0, seconds.isFinite ? seconds : 0))\nreturn \"\""
    case .next:
      body = "next\nreturn \"\""
    case .previous:
      body = "previous\nreturn \"\""
    }
    let output = try run(
      """
      with timeout of 4 seconds
        tell application id "org.videolan.vlc"
          \(body)
        end tell
      end timeout
      """)
    guard case .setPlaying = action else { return nil }
    return try playbackSample(from: output)
  }

  private func performNative(_ action: MediaAction, track: Track) throws -> PlaybackSample? {
    let player = track.player
    if player == .quickTime { return try performQuickTime(action, track: track) }
    if player == .vlc { return try performVLC(action) }
    guard player.supportsTransportCommands else { return nil }
    let body: String
    if case .setPlaying(let playing) = action {
      body = """
        set reportedState to player state
        if (reportedState is playing) is not \(playing) then
          \(action.script)
          set reportedState to player state
          if (reportedState is playing) is not \(playing) then
            delay 0.08
            set reportedState to player state
          end if
        end if
        set stateText to "paused"
        if reportedState is playing then set stateText to "playing"
        if reportedState is stopped then set stateText to "stopped"
        set positionText to ""
        try
          set positionText to player position as text
        on error number -1728
          set positionText to ""
        end try
        return stateText & (character id 31) & positionText
        """
    } else {
      body = action.script
    }
    let output = try run(
      """
      with timeout of 4 seconds
        tell application \(player.scriptTarget)
          \(body)
        end tell
      end timeout
      """)
    guard case .setPlaying = action else { return nil }
    return try playbackSample(from: output)
  }

  func perform(_ action: MediaAction, on track: Track) throws -> PlaybackSample? {
    try Task.checkCancellation()
    guard track.player.isBrowser else { return try performNative(action, track: track) }

    guard let wIdx = track.tabWindowIndex, let tIdx = track.tabIndex, let url = track.sourceURL
    else {
      throw ScriptFailure(permissionDenied: false, sourceChanged: true)
    }

    let js: String
    switch action {
    case .setPlaying(let playing):
      js = """
        (() => {
          \(Self.mediaElementJS)
          if (!a) return 'none';
          if (\(playing)) {
            if (a.paused || a.ended) a.play()?.catch(() => false);
          } else if (!a.paused) {
            a.pause();
          }
          const state = !a.paused && !a.ended ? 'playing' : 'paused';
          return [state, a.currentTime].join(String.fromCharCode(31));
        })()
        """
    case .seek(let seconds):
      let target = max(0, seconds.isFinite ? seconds : 0)
      js =
        "(() => { \(Self.mediaElementJS) if (!a) return 'none'; a.currentTime = \(target); return 'ok'; })()"
    case .next:
      js =
        "(() => { const btn = document.querySelector('.ytp-next-button, [aria-label*=\"Next\" i], button[data-testid=\"control-button-skip-forward\"]'); if (btn) { btn.click(); return 'ok'; } const a = document.querySelector('video, audio'); if (a && Number.isFinite(a.duration)) { a.currentTime = Math.min(a.duration, a.currentTime + 15); return 'ok'; } return 'none'; })()"
    case .previous:
      js =
        "(() => { const a = document.querySelector('video, audio'); if (a && a.currentTime > 4) { a.currentTime = 0; return 'ok'; } const btn = document.querySelector('.ytp-prev-button, [aria-label*=\"Previous\" i], button[data-testid=\"control-button-skip-back\"]'); if (btn) { btn.click(); return 'ok'; } if (a) { a.currentTime = 0; return 'ok'; } return 'none'; })()"
    }

    let tab = BrowserTabCandidate(
      windowIndex: wIdx, tabIndex: tIdx, active: false, url: url, title: track.title)
    let output: String
    do {
      output = try executeBrowserJavaScript(js, player: track.player, tab: tab)
    } catch let failure as ScriptFailure where failure.sourceChanged {
      let matchingTabs = try browserTabs(track.player).filter { $0.url == url }
      guard matchingTabs.count == 1, let movedTab = matchingTabs.first,
        movedTab.windowIndex != wIdx || movedTab.tabIndex != tIdx
      else { throw failure }
      output = try executeBrowserJavaScript(js, player: track.player, tab: movedTab)
    }
    if output == "none" { throw ScriptFailure(permissionDenied: false, mediaUnavailable: true) }
    guard case .setPlaying = action else { return nil }
    return try playbackSample(from: output)
  }

  private func playbackSample(from output: String) throws -> PlaybackSample {
    guard let sample = PlaybackSample.parse(output) else {
      throw ScriptFailure(permissionDenied: false)
    }
    return sample
  }

  func focusTab(for track: Track) throws {
    guard track.player.isBrowser, let wIdx = track.tabWindowIndex, let tIdx = track.tabIndex else {
      return
    }
    let selectCommand: String
    if track.player == .safari {
      selectCommand = "set current tab of window wIdx to tab tIdx of window wIdx"
    } else if track.player == .arc {
      selectCommand = "select tab tIdx of window wIdx"
    } else {
      selectCommand = "set active tab index of window wIdx to tIdx"
    }
    let script = """
      on run argv
        with timeout of 3 seconds
          set wIdx to item 1 of argv as integer
          set tIdx to item 2 of argv as integer
          tell application \(track.player.scriptTarget)
            try
              set index of window wIdx to 1
            end try
            try
              \(selectCommand)
            end try
            activate
          end tell
        end timeout
      end run
      """
    _ = try run(script, arguments: [String(wIdx), String(tIdx)])
  }

  func musicLyrics(matching track: Track) throws -> String {
    try run(
      """
      on run argv
        with timeout of 3 seconds
          tell application "/System/Applications/Music.app"
            if player state is stopped then return ""
            try
              if (name of current track as text) is not (item 1 of argv) then return ""
              if (artist of current track as text) is not (item 2 of argv) then return ""
              if (item 3 of argv) is not "" and (persistent ID of current track as text) is not (item 3 of argv) then return ""
              return lyrics of current track as text
            on error
              return ""
            end try
          end tell
        end timeout
      end run
      """, arguments: [track.title, track.artist, track.artworkReference]
    )
  }

  func musicArtwork(matching track: Track) throws -> Data? {
    guard track.player == .music || track.player == .tv else { return nil }
    let target = FileManager.default.temporaryDirectory.appendingPathComponent(
      "arclet-art-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: target) }
    let script = """
      on run argv
        with timeout of 4 seconds
          tell application \(track.player.scriptTarget)
            if player state is stopped then return ""
            if (name of current track as text) is not (item 2 of argv) then return ""
            if (item 3 of argv) is not "" and (persistent ID of current track as text) is not (item 3 of argv) then return ""
            set artworkBytes to raw data of artwork 1 of current track
          end tell
          set outputFile to open for access (POSIX file (item 1 of argv)) with write permission
          try
            write artworkBytes to outputFile
          on error errorMessage number errorNumber
            close access outputFile
            error errorMessage number errorNumber
          end try
          close access outputFile
        end timeout
      end run
      """
    _ = try run(script, arguments: [target.path, track.title, track.artworkReference])
    let size = try target.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard (1...8_000_000).contains(size) else { return nil }
    return try Data(contentsOf: target)
  }

  private func run(_ script: String, arguments: [String] = []) throws -> String {
    let pid = Process()
    let stdout = Pipe()
    let stderr = Pipe()
    pid.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    pid.arguments = ["-e", script, "--"] + arguments
    pid.standardOutput = stdout
    pid.standardError = stderr
    try pid.run()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    let errors = stderr.fileHandleForReading.readDataToEndOfFile()
    pid.waitUntilExit()
    guard pid.terminationStatus == 0 else {
      throw ScriptFailure.fromDiagnostic(String(decoding: errors, as: UTF8.self))
    }
    var value = String(decoding: output, as: UTF8.self)
    if value.last == "\n" { value.removeLast() }
    return value
  }
}

@MainActor
@Observable
final class MediaController {
  private let scripts = MusicScripts()
  private let readSource: @Sendable (Player, Track?) async throws -> Track?
  private let runningSources: @MainActor () -> [Player]
  private let sendCommand: @Sendable (MediaAction, Track) async throws -> PlaybackSample?
  private let defaults: UserDefaults
  private var connected: Set<String>
  private var denied: Set<String> = []
  private var lastTrackSignature: String?
  private var artworkTask: Task<Void, Never>?
  private var refreshTask: Task<Void, Never>?
  private var commandTask: Task<Void, Never>?
  private var activeCommand: MediaAction?
  private var queuedPlayback: Bool?
  private var queuedSeek: Double?
  private var playbackRevision = 0
  private var retainedTrack: Track?
  private var recentBrowserTracks: [Player: Track] = [:]
  private var recentLocalTracks: [Player: Track] = [:]
  private var launchingPlayer: Player?
  private var faviconCache: [String: (image: NSImage, data: Data)] = [:]
  private var localArtworkCache: [String: Data] = [:]

  var track: Track?
  private(set) var artwork: NSImage?
  private(set) var favicon: NSImage?
  private(set) var albumTheme: AlbumTheme?
  let meter = PlaybackMeter()
  let lyricController: LyricsController
  private var statusMessage: String?
  private var playbackError: String?
  var browserSetupPlayer: Player? {
    guard let track, track.player.isBrowser, track.needsBrowserSetup else { return nil }
    return track.player
  }
  var message: String? {
    if let player = browserSetupPlayer { return browserSetupMessage(player) }
    return playbackError ?? statusMessage
  }
  var canControlPlayback: Bool {
    activeCommand == nil && track != nil && browserSetupPlayer == nil
      && track?.player.supportsTransportCommands == true
  }
  var canSkipTracks: Bool { canControlPlayback }
  var runningPlayers: [Player] = []
  var availableSources: [Player] {
    Player.allCases.filter {
      $0.isPrimaryMusicPlayer || runningPlayers.contains($0) || track?.player == $0
        || chosenPlayer == $0
    }
  }
  private(set) var chosenPlayer: Player?
  private(set) var isSwitchingSource = false
  var autoDetectBrowsers: Bool {
    didSet {
      defaults.set(autoDetectBrowsers, forKey: "autoDetectBrowsers")
      refresh()
    }
  }
  var autoDetectLocalPlayers: Bool {
    didSet {
      defaults.set(autoDetectLocalPlayers, forKey: "autoDetectLocalPlayers")
      refresh()
    }
  }
  var shouldPoll: Bool { !connected.isEmpty || autoDetectBrowsers || autoDetectLocalPlayers }

  init(
    defaults: UserDefaults = .standard,
    runningSources: (@MainActor () -> [Player])? = nil,
    readSource: (@Sendable (Player, Track?) async throws -> Track?)? = nil,
    sendCommand: (@Sendable (MediaAction, Track) async throws -> PlaybackSample?)? = nil
  ) {
    self.defaults = defaults
    self.runningSources =
      runningSources ?? {
        let ids = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return Player.allCases.filter { ids.contains($0.id) }
      }
    let metadataScripts = Dictionary(
      uniqueKeysWithValues: Player.allCases.map { ($0, MusicScripts()) })
    self.readSource = readSource ?? { try await metadataScripts[$0]?.metadata($0, retaining: $1) }
    let commandScripts = Dictionary(
      uniqueKeysWithValues: Player.allCases.map { ($0, MusicScripts()) })
    self.sendCommand = sendCommand ?? { try await commandScripts[$1.player]?.perform($0, on: $1) }
    lyricController = LyricsController(defaults: defaults)
    connected = Set(defaults.stringArray(forKey: "connectedPlayers") ?? [])
    autoDetectBrowsers = defaults.object(forKey: "autoDetectBrowsers") as? Bool ?? true
    autoDetectLocalPlayers = defaults.object(forKey: "autoDetectLocalPlayers") as? Bool ?? true
  }

  func togglePlayback() {
    if let track, track.player.supportsTransportCommands { action(.setPlaying(!track.playing)) }
  }

  func isConnected(_ player: Player) -> Bool {
    connected.contains(player.id)
      || (player.isBrowser && autoDetectBrowsers)
      || (player.isLocalPlayer && autoDetectLocalPlayers)
  }

  func connect(_ player: Player) {
    connected.insert(player.id)
    denied.remove(player.id)
    defaults.set(Array(connected), forKey: "connectedPlayers")
    selectSource(player)
    if runningSources().contains(player) {
      refresh()
    } else {
      launchingPlayer = player
      launch(player, activating: false)
    }
  }

  func useAutomaticSource() {
    guard chosenPlayer != nil else { return }
    selectSource(nil)
    refresh()
  }

  private func selectSource(_ player: Player?) {
    chosenPlayer = player
    launchingPlayer = nil
    playbackRevision += 1
    refreshTask?.cancel()
    refreshTask = nil
    retainedTrack = nil
    playbackError = nil
    statusMessage = nil
    isSwitchingSource = player != nil && player != track?.player
    if isSwitchingSource {
      commandTask?.cancel()
      commandTask = nil
      activeCommand = nil
      queuedPlayback = nil
      queuedSeek = nil
      update(nil)
    }
  }

  func open(_ player: Player) { launch(player, activating: true) }

  private func launch(_ player: Player, activating: Bool) {
    guard let location = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.id)
    else {
      statusMessage = "\(player.rawValue) is not installed."
      if !activating {
        launchingPlayer = nil
        isSwitchingSource = false
      }
      return
    }
    let revision = playbackRevision
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = activating
    NSWorkspace.shared.openApplication(at: location, configuration: configuration) {
      [weak self] _, error in
      let failed = error != nil
      Task { @MainActor in
        guard let self, activating || self.playbackRevision == revision else { return }
        if !activating { self.launchingPlayer = nil }
        if failed {
          self.statusMessage = "Could not open \(player.rawValue)."
          if !activating { self.isSwitchingSource = false }
        } else {
          self.refresh()
        }
      }
    }
  }

  func focusSource() {
    guard let current = track else { return }
    if current.player.isBrowser {
      Task { [weak self] in
        guard let self else { return }
        do {
          try await scripts.focusTab(for: current)
        } catch {
          open(current.player)
        }
      }
    } else {
      open(current.player)
    }
  }

  func refresh() {
    guard refreshTask == nil, activeCommand == nil, launchingPlayer == nil else { return }
    let running = runningSources()
    if runningPlayers != running { runningPlayers = running }
    let chosen = chosenPlayer
    let sources = running.filter {
      (chosen == nil || $0 == chosen) && isConnected($0) && !denied.contains($0.id)
    }
    guard !sources.isEmpty else {
      isSwitchingSource = false
      update(nil)
      return
    }

    let revision = playbackRevision
    let retained = retainedTrack
    refreshTask = Task { [weak self] in
      guard let self else { return }
      defer {
        if !Task.isCancelled {
          refreshTask = nil
          if revision != playbackRevision, activeCommand == nil { refresh() }
        }
      }
      let runningSet = Set(running)
      recentLocalTracks = recentLocalTracks.filter { runningSet.contains($0.key) }
      var tracks: [Track] = []
      for player in sources {
        guard !Task.isCancelled, revision == playbackRevision else { return }
        do {
          let previous = retained?.player == player ? retained : nil
          let hint: Track?
          if let previous {
            hint = previous
          } else if player.isLocalPlayer {
            hint = (self.track?.player == player ? self.track : nil) ?? recentLocalTracks[player]
          } else if chosen == player {
            hint = recentBrowserTracks[player]
          } else {
            hint = self.track?.player == player && self.track?.playing == true ? self.track : nil
          }
          if let track = try await readSource(player, hint) {
            tracks.append(track)
          }
        } catch {
          guard !Task.isCancelled, revision == playbackRevision else { return }
          if let failure = error as? ScriptFailure, failure.permissionDenied {
            denied.insert(player.id)
            if (!player.isBrowser && !player.isLocalPlayer) || chosen == player {
              statusMessage =
                "Allow \(player.rawValue) in System Settings → Privacy & Security → Automation."
            }
          } else if chosen == player {
            statusMessage = "Arclet could not read \(player.rawValue) playback."
          }
        }
      }
      guard !Task.isCancelled, revision == playbackRevision else { return }
      let selected = Self.preferredTrack(in: tracks, chosen: chosen, retaining: retained)
      if selected != nil, chosen != nil || denied.isEmpty { statusMessage = nil }
      isSwitchingSource = false
      update(selected)
    }
  }

  static func preferredTrack(in tracks: [Track], chosen: Player?, retaining: Track?) -> Track? {
    if let chosen { return tracks.first { $0.player == chosen } }
    return tracks.first { !$0.player.isBrowser && $0.playing }
      ?? tracks.first(where: \.playing)
      ?? tracks.first { $0.signature == retaining?.signature }
      ?? tracks.first { !$0.player.isBrowser }
      ?? tracks.first
  }

  func action(_ action: MediaAction) {
    guard let current = track, current.player.supportsTransportCommands else { return }
    var command = action
    switch action {
    case .setPlaying(let playing):
      retainedTrack = current
      if !current.needsBrowserSetup { track = current.settingPlayback(playing) }
      if activeCommand != nil {
        queuedPlayback = playing
        return
      }
    case .seek(let position):
      if activeCommand == .previous || activeCommand == .next { return }
      let updated = current.seeking(to: position, at: Date())
      track = updated
      if activeCommand != nil {
        queuedSeek = updated.position
        return
      }
      command = .seek(updated.position)
    case .previous, .next:
      guard activeCommand == nil else { return }
    }

    playbackRevision += 1
    let revision = playbackRevision
    activeCommand = command
    playbackError = nil
    commandTask = Task { [weak self] in
      guard let self else { return }
      var confirmed = current
      var failure: String?
      var needsRefresh = false
      while !Task.isCancelled, let sent = activeCommand {
        failure = nil
        let started = Date()
        do {
          let sample = try await sendCommand(sent, current)
          guard !Task.isCancelled else { return }
          switch sent {
          case .setPlaying(let playing):
            if let sample {
              if confirmed.needsBrowserSetup || confirmed.playbackRate == nil {
                needsRefresh = true
              }
              confirmed = confirmed.sampled(
                playing: sample.playing,
                position: sample.position ?? confirmed.elapsed(at: started), at: sample.date)
              confirmed.needsBrowserSetup = false
              if sample.playing != playing {
                failure =
                  "\(current.player.rawValue) did not \(playing ? "resume" : "pause") playback."
              }
            } else {
              confirmed = confirmed.settingPlayback(playing)
            }
          case .seek(let seconds):
            confirmed = confirmed.seeking(to: seconds, at: Date())
            needsRefresh = true
          case .previous, .next:
            needsRefresh = true
          }
        } catch {
          guard !Task.isCancelled else { return }
          failure = commandError(error, player: current.player)
          if current.player.isBrowser, (error as? ScriptFailure)?.javascriptDisabled == true {
            confirmed.needsBrowserSetup = true
          }
          needsRefresh = true
        }
        activeCommand = nextCommand(playing: confirmed.playing)
      }
      guard !Task.isCancelled else { return }
      commandTask = nil
      if track?.signature == current.signature { track = confirmed }
      if retainedTrack?.signature == current.signature {
        retainedTrack = confirmed.playing ? nil : confirmed
      }
      if revision == playbackRevision { playbackError = failure }
      if needsRefresh || revision != playbackRevision { refresh() }
    }
  }

  private func nextCommand(playing: Bool) -> MediaAction? {
    if let queuedPlayback {
      self.queuedPlayback = nil
      if queuedPlayback != playing { return .setPlaying(queuedPlayback) }
    }
    guard let queuedSeek else { return nil }
    self.queuedSeek = nil
    return .seek(queuedSeek)
  }

  private func commandError(_ error: Error, player: Player) -> String {
    if let failure = error as? ScriptFailure {
      if failure.permissionDenied {
        return "Allow \(player.rawValue) in System Settings → Privacy & Security → Automation."
      }
      if player.isBrowser {
        if failure.sourceChanged { return "The browser tab changed. Try the control again." }
        if failure.mediaUnavailable { return "Arclet could not find audio or video in this tab." }
        if failure.javascriptDisabled { return browserSetupMessage(player) }
      }
    }
    return "The playback command could not be sent to \(player.rawValue)."
  }

  private func browserSetupMessage(_ player: Player) -> String {
    switch player {
    case .chrome:
      "In Chrome, choose View → Developer → Allow JavaScript from Apple Events."
    case .safari:
      "In Safari, choose Develop → Allow JavaScript from Apple Events."
    default:
      "In \(player.rawValue), enable Allow JavaScript from Apple Events in the developer menu."
    }
  }

  private func update(_ newTrack: Track?) {
    if let newTrack, newTrack.player.isBrowser { recentBrowserTracks[newTrack.player] = newTrack }
    if let newTrack, newTrack.player.isLocalPlayer { recentLocalTracks[newTrack.player] = newTrack }
    if retainedTrack?.signature != newTrack?.signature || newTrack?.playing == true {
      retainedTrack = nil
    }
    if let track, let newTrack,
      track.signature != newTrack.signature
        || track.needsBrowserSetup && !newTrack.needsBrowserSetup
    {
      playbackError = nil
    }
    let stableTrack = newTrack?.stabilizingClock(from: track)
    if stableTrack != track { track = stableTrack }
    let key = newTrack?.signature
    guard key != lastTrackSignature else { return }
    lastTrackSignature = key
    artworkTask?.cancel()
    artwork = nil
    favicon = nil
    albumTheme = nil
    if let newTrack, newTrack.player == .music {
      let scripts = scripts
      lyricController.select(newTrack) {
        try? await scripts.musicLyrics(matching: newTrack)
      }
    } else {
      lyricController.select(newTrack)
    }
    guard let newTrack, let key else { return }
    let hostKey = newTrack.sourceURL?.host?.lowercased()
    let cachedFavicon = hostKey.flatMap { faviconCache[$0] }
    if let cachedFavicon { favicon = cachedFavicon.image }
    artworkTask = Task { [weak self] in
      guard let self else { return }
      let artData = await fetchArtworkData(for: newTrack)
      let resolvedFavicon: (image: NSImage, data: Data)?
      if let cachedFavicon {
        resolvedFavicon = cachedFavicon
      } else if newTrack.player.isBrowser, let sourceURL = newTrack.sourceURL {
        let fetched = await fetchFavicon(for: sourceURL, explicit: newTrack.faviconURL)
        if let fetched, let host = sourceURL.host?.lowercased() {
          faviconCache[host] = fetched
        }
        resolvedFavicon = fetched
      } else {
        resolvedFavicon = nil
      }
      guard !Task.isCancelled, track?.signature == key else { return }
      if let resolvedFavicon { favicon = resolvedFavicon.image }
      let themeSource = artData ?? resolvedFavicon?.data
      let theme =
        if let themeSource {
          await Task.detached(priority: .utility) { AlbumTheme.sample(themeSource) }.value
        } else {
          AlbumTheme?.none
        }
      guard !Task.isCancelled, track?.signature == key else { return }
      if let artData { artwork = NSImage(data: artData) }
      albumTheme = theme
    }
  }

  private func fetchArtworkData(for track: Track) async -> Data? {
    if track.player == .music || track.player == .tv {
      return try? await scripts.musicArtwork(matching: track)
    }
    let fileURL = track.sourceURL?.isFileURL == true ? track.sourceURL : nil
    let localURL =
      fileURL
      ?? URL(string: track.artworkReference).flatMap { $0.isFileURL ? $0 : nil }
    if let localURL {
      if let cached = localArtworkCache[localURL.path] { return cached }
      let loaded = await LocalMediaArtwork.load(for: localURL).artwork
      if let loaded {
        if localArtworkCache.count >= 16, let firstKey = localArtworkCache.keys.first {
          localArtworkCache.removeValue(forKey: firstKey)
        }
        localArtworkCache[localURL.path] = loaded
      }
      return loaded
    }
    guard let url = URL(string: track.artworkReference) else { return nil }
    if track.player == .spotify {
      guard url.scheme == "https", let host = url.host,
        host == "i.scdn.co" || host.hasSuffix(".spotifycdn.com")
      else { return nil }
      return await fetchImageData(from: url)?.data
    }
    guard BrowserMediaSite.isAllowedMediaURL(url) else { return nil }
    return await fetchImageData(from: url)?.data
  }

  private func fetchFavicon(for pageURL: URL, explicit: URL?) async
    -> (image: NSImage, data: Data)?
  {
    for candidate in FaviconResolver.candidates(for: pageURL, explicit: explicit) {
      if let result = await fetchImageData(from: candidate) {
        return result
      }
    }
    return nil
  }

  private func fetchImageData(from url: URL) async -> (image: NSImage, data: Data)? {
    var request = URLRequest(url: url)
    request.timeoutInterval = 5
    guard let (received, response) = try? await URLSession.shared.data(for: request),
      let status = response as? HTTPURLResponse, status.statusCode == 200,
      received.count <= 8_000_000,
      let image = NSImage(data: received), image.isValid,
      image.size.width > 0, image.size.height > 0
    else { return nil }
    return (image, received)
  }
}
