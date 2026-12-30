import AppKit
import Combine
import CryptoKit
import os

private let lyricsLog = Logger(subsystem: "app.tact", category: "lyrics")

/// One line of a song and when it is sung.
struct LyricLine: Identifiable, Equatable {
    let id: Int
    let time: Double
    /// Empty: a while without singing.
    let text: String

    var isPause: Bool { text.isEmpty }
}

/// Reads the LRC format: "[01:23.45] words", several times per line allowed.
enum LRC {
    static func parse(_ source: String) -> [LyricLine] {
        var found: [(time: Double, text: String)] = []
        var shift = 0.0
        for row in source.split(whereSeparator: \.isNewline).prefix(mostRows) {
            var rest = Substring(row).drop(while: \.isWhitespace)
            var times: [Double] = []
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<end]
                if let time = seconds(tag) { times.append(time) }
                if tag.hasPrefix("offset:"), let ms = Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) {
                    shift = Outside.number(ms / 1000, in: -600...600, else: 0)
                }
                rest = rest[rest.index(after: end)...].drop(while: \.isWhitespace)
            }
            // Times of single words, <01:23.45>, are left out.
            let text = Outside.text(String(rest)).replacingOccurrences(of: "<[0-9:.]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            // Some mark a pause with a note.
            let words = text.trimmingCharacters(in: CharacterSet(charactersIn: "♪♫ ")).isEmpty ? "" : text
            for time in times { found.append((max(0, time - shift), words)) }
        }
        found.sort { $0.time < $1.time }
        if let first = found.first, first.time > pause, !first.text.isEmpty { found.insert((0, ""), at: 0) }
        // Only a pause worth waiting for gets its dots; none after the last line.
        var kept: [(time: Double, text: String)] = []
        for (i, line) in found.enumerated() {
            if line.text.isEmpty {
                guard i + 1 < found.count, found[i + 1].time - line.time >= pause, kept.last?.text.isEmpty != true else { continue }
            }
            kept.append(line)
        }
        while kept.last?.text.isEmpty == true { kept.removeLast() }
        return kept.enumerated().map { LyricLine(id: $0.offset, time: $0.element.time, text: $0.element.text) }
    }

    private static let pause = 4.0
    /// No song has more.
    static let mostRows = 2000

    private static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":")
        guard parts.count == 2, let minutes = Double(parts[0]), let rest = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else { return nil }
        // Anyone can add words there, so also a line at minute "inf".
        let time = minutes * 60 + rest
        return time.isFinite && (0...86_400).contains(time) ? time : nil
    }
}

/// The words of the song that plays, and the line being sung.
///
/// They come from LRCLIB (lrclib.net), a free and open collection. Title and artist are sent
/// there, only while a Lyrics widget is on, and never for videos in a browser.
/// What was found is kept, so a song is asked for once.
@MainActor
final class LyricsService: ObservableObject {
    static let shared = LyricsService()

    enum Status: Equatable {
        /// Nothing plays.
        case silent
        case loading
        /// Words with times.
        case synced
        /// Words without times.
        case plain
        case instrumental
        /// Nobody has added words for this song, or a video plays.
        case none
        case failed
    }

    @Published private(set) var status: Status = .silent
    @Published private(set) var lines: [LyricLine] = []
    /// The line being sung; nil before the first.
    @Published private(set) var index: Int?
    /// During a pause: how many of the three dots are lit.
    @Published private(set) var dots = 0

    private struct Song: Hashable {
        var title: String, artist: String, album: String
    }

    private let player = NowPlayingService.shared
    private var active = false
    private var song: Song?
    private var watch: AnyCancellable?
    private var search: Task<Void, Never>?
    private var clock: Timer?
    /// A line lights up a moment before it is sung, as the eye expects it.
    private static let lead = 0.18

    private init() {}

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        if value {
            watch = player.$info.receive(on: DispatchQueue.main).sink { [weak self] info in
                MainActor.assumeIsolated { self?.follow(info) }
            }
        } else {
            watch = nil
            search?.cancel()
            clock?.invalidate()
            song = nil
            show([], .silent)
        }
    }

    /// Jumps to a line in the song.
    func play(from line: LyricLine) {
        guard status == .synced else { return }
        player.seek(to: line.time)
        tick()
    }

    /// The line being sung as plain text, for the menu bar.
    var current: String? {
        guard status == .synced, let index, lines.indices.contains(index), !lines[index].isPause else { return nil }
        return lines[index].text
    }

    /// Words of your own instead of a song's (previews, tests).
    func rehearse(_ lines: [LyricLine], index: Int?, dots: Int = 0, status: Status = .synced) {
        self.lines = lines
        self.index = index
        self.dots = dots
        self.status = status
    }

    // MARK: Following the song

    private func follow(_ info: NowPlayingInfo?) {
        guard let info else {
            search?.cancel()
            song = nil
            show([], .silent)
            return
        }
        let next = Song(title: info.title, artist: info.artist, album: info.album)
        guard next != song else { tick(); return }
        song = next
        search?.cancel()
        if DemoStage.isOn {
            show(DemoStage.lyrics, .synced)
            return tick()
        }
        guard Self.mayAsk(info) else { show([], .none); return }
        show([], .loading)
        search = Task { [weak self] in
            // Title, album and length often arrive one after the other.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self, let now = self.player.info, self.song == next else { return }
            let result = await LyricsLibrary.find(title: next.title, artist: next.artist, album: next.album, duration: now.duration)
            guard !Task.isCancelled, self.song == next else { return }
            self.take(result)
        }
    }

    private func take(_ result: LyricsLibrary.Result) {
        switch result {
        case .words(let words):
            let timed = words.synced.map(LRC.parse) ?? []
            if !timed.isEmpty {
                show(timed, .synced)
                tick()
            } else if words.instrumental {
                show([], .instrumental)
            } else if let plain = words.plain, !plain.isEmpty {
                let rows = plain.components(separatedBy: .newlines).prefix(LRC.mostRows)
                    .map { Outside.text($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }
                show(rows.enumerated().map { LyricLine(id: $0.offset, time: 0, text: $0.element) }, .plain)
            } else {
                show([], .none)
            }
        case .nothing: show([], .none)
        case .noAnswer:
            show([], .failed)
            // Once more in a while; a change of the song's state asks again right away.
            song = nil
            search = Task { [weak self] in
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self, self.active, self.song == nil else { return }
                self.follow(self.player.info)
            }
        }
        lyricsLog.info("lyrics: \(String(describing: self.status), privacy: .public), \(self.lines.count, privacy: .public) lines")
    }

    private func show(_ lines: [LyricLine], _ status: Status) {
        clock?.invalidate()
        clock = nil
        if self.lines != lines { self.lines = lines }
        if index != nil { index = nil }
        if dots != 0 { dots = 0 }
        if self.status != status { self.status = status }
    }

    /// Videos in a browser have no album. What you watch there is nobody else's business.
    private static func mayAsk(_ info: NowPlayingInfo) -> Bool {
        guard !info.title.isEmpty, !info.artist.isEmpty else { return false }
        return !(info.album.isEmpty && browsers.contains { (info.bundleID ?? "").lowercased().hasPrefix($0) })
    }

    private static let browsers = ["com.apple.safari", "com.apple.webkit", "com.google.chrome", "com.brave.browser", "org.mozilla",
                                   "com.microsoft.edgemac", "company.thebrowser", "com.operasoftware", "com.vivaldi", "org.chromium",
                                   "com.duckduckgo", "app.zen-browser", "com.kagi"]

    // MARK: Time

    /// Finds the line of this moment, then sleeps until the next one is due.
    private func tick() {
        clock?.invalidate()
        clock = nil
        guard active, status == .synced, let info = player.info else { return }
        let now = info.elapsed(at: Date()) + Self.lead
        let at = lines.lastIndex { $0.time <= now }
        var due = lines.indices.contains((at ?? -1) + 1) ? lines[(at ?? -1) + 1].time : nil
        var lit = 0
        if let at, lines[at].isPause, let end = due {
            // The dots light up one after the other over the pause.
            let third = (end - lines[at].time) / 3
            lit = min(3, Int((now - lines[at].time) / third) + 1)
            if lit < 3 { due = lines[at].time + third * Double(lit) }
        }
        if at != index { index = at }
        if lit != dots { dots = lit }
        guard info.isPlaying, let due else { return }
        let timer = Timer(timeInterval: max(0.02, (due - now) / max(info.rate, 0.1)), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }
}

/// Asks LRCLIB and keeps what it found.
enum LyricsLibrary {
    struct Words: Codable, Equatable {
        var synced: String?
        var plain: String?
        var instrumental = false
        /// How long the recording is that the times belong to.
        var duration = 0.0
    }

    enum Result {
        case words(Words)
        case nothing
        case noAnswer
    }

    struct Record: Decodable {
        var trackName: String?
        var artistName: String?
        var albumName: String?
        var duration: Double?
        var instrumental: Bool?
        var plainLyrics: String?
        var syncedLyrics: String?

        var words: Words { Words(synced: syncedLyrics, plain: plainLyrics, instrumental: instrumental ?? false, duration: duration ?? 0) }
    }

    static func find(title: String, artist: String, album: String, duration: Double) async -> Result {
        let file = cacheFile(title, artist, album)
        if let data = try? Data(contentsOf: file), let words = try? JSONDecoder().decode(Words.self, from: data),
           duration <= 0 || words.synced == nil || abs(words.duration - duration) <= 3 { return .words(words) }

        let name = clean(title), singer = mainArtist(artist)
        var answered = false
        var best: Record?
        for query in [["track_name": name, "artist_name": singer], ["q": singer + " " + name]] {
            guard let records = await ask(query) else { continue }
            answered = true
            best = pick(records, title: name, artist: singer, album: album, duration: duration)
            if best?.syncedLyrics?.isEmpty == false { break }
        }
        guard let best else { return answered ? .nothing : .noAnswer }
        if let data = try? JSONEncoder().encode(best.words) {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
        return .words(best.words)
    }

    private static func ask(_ query: [String: String]) async -> [Record]? {
        var parts = URLComponents(string: "https://lrclib.net/api/search")!
        parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // A plain "+" would arrive as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Tact (macOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await Web.data(for: request), response?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode([Record].self, from: data)
    }

    /// The same song in the same recording: another length means other times.
    static func pick(_ records: [Record], title: String, artist: String, album: String, duration: Double) -> Record? {
        let name = plain(title), singer = plain(artist)
        func score(_ record: Record) -> Double? {
            let theirs = plain(clean(record.trackName ?? "")), by = plain(record.artistName ?? "")
            guard !theirs.isEmpty, theirs == name || theirs.hasPrefix(name) || name.hasPrefix(theirs),
                  by.contains(singer) || singer.contains(by) else { return nil }
            let off = duration > 0 ? abs((record.duration ?? 0) - duration) : 0
            let synced = record.syncedLyrics?.isEmpty == false
            if synced && off > 3 { return nil }
            guard synced || record.plainLyrics?.isEmpty == false || record.instrumental == true else { return nil }
            return (synced ? 100 : 0) - off * 4 + (theirs == name ? 10 : 0) + (plain(record.albumName ?? "") == plain(album) ? 5 : 0)
        }
        return records.compactMap { record in score(record).map { (record, $0) } }.max { $0.1 < $1.1 }?.0
    }

    /// "Song (feat. Someone) [Remastered 2011]" → "Song"
    static func clean(_ title: String) -> String {
        var text = title
        for pattern in ["\\s*[\\(\\[](feat|ft|with|prod|official|lyric|audio|video|remaster|explicit|bonus|deluxe)[^\\)\\]]*[\\)\\]]",
                        "\\s*[\\(\\[][^\\)\\]]*(remaster(ed)?|version)[\\)\\]]",
                        "\\s+-\\s+[^-]*remaster(ed)?.*$", "\\s+(feat|ft)\\.\\s.*$"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        text = text.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? title : text
    }

    /// The first of several: "65Goonz, Lucio101 & Nizi19" → "65Goonz"
    static func mainArtist(_ artist: String) -> String {
        let first = artist.replacingOccurrences(of: "\\s*(,|;|&|\\sx\\s|\\sfeat\\.|\\sft\\.).*$", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        return first.isEmpty ? artist : first
    }

    private static func plain(_ text: String) -> String {
        String(text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
            .unicodeScalars.filter(CharacterSet.alphanumerics.contains).map(Character.init))
    }

    private static func cacheFile(_ parts: String...) -> URL {
        let key = SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("app.tact.mac/lyrics/\(key).json")
    }
}
