import AppKit
import ApplicationServices
import OSLog
import Security

private let usageLog = Logger(subsystem: "app.tact", category: "claude-usage")

// MARK: - Crypto prices

/// Prices from CoinGecko's free public API (no account needed), every 90 seconds,
/// with each coin's logo and the last 24 hours for the little chart.
@MainActor
final class CryptoService: ObservableObject {
    static let shared = CryptoService()

    struct Quote: Equatable {
        var price: Double
        var change24h: Double
    }

    /// Coin ids as CoinGecko names them, with the ticker shown in Tact.
    static let coins: [(id: String, ticker: String, name: String)] = [
        ("bitcoin", "BTC", "Bitcoin"),
        ("ethereum", "ETH", "Ethereum"),
        ("solana", "SOL", "Solana"),
        ("ripple", "XRP", "XRP"),
        ("binancecoin", "BNB", "BNB"),
        ("dogecoin", "DOGE", "Dogecoin"),
        ("cardano", "ADA", "Cardano"),
        ("tron", "TRX", "TRON"),
        ("avalanche-2", "AVAX", "Avalanche"),
        ("chainlink", "LINK", "Chainlink"),
        ("toncoin", "TON", "Toncoin"),
        ("litecoin", "LTC", "Litecoin")
    ]

    /// What a new crypto widget shows: Bitcoin first, then the next biggest coins.
    static let defaultCoins = ["bitcoin", "ethereum", "solana", "ripple", "dogecoin"]
    static let defaultCurrency = "usd"

    static func ticker(_ id: String) -> String { coins.first { $0.id == id }?.ticker ?? id.uppercased() }
    static func name(_ id: String) -> String { coins.first { $0.id == id }?.name ?? id.capitalized }

    @Published private(set) var quotes: [String: Quote] = [:]
    /// Recent prices per coin for the little chart, oldest first.
    @Published private(set) var history: [String: [Double]] = [:]
    /// Each coin's logo, loaded once.
    @Published private(set) var logos: [String: NSImage] = [:]
    @Published private(set) var currency = CryptoService.defaultCurrency
    @Published private(set) var failed = false

    private var wanted: Set<String> = []
    private var timer: Timer?
    private var task: Task<Void, Never>?
    private var loadingLogos: Set<String> = []

    private init() {}

    /// Called whenever the widgets change. Polls only while a crypto widget exists.
    func configure(coins: Set<String>, currency: String) {
        let changed = coins != wanted || currency != self.currency
        wanted = coins
        if currency != self.currency {
            self.currency = currency
            quotes = [:]
            history = [:]
        }
        if coins.isEmpty {
            timer?.invalidate()
            timer = nil
            return
        }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 90, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        if changed { refresh() }
    }

    func refresh() {
        guard !wanted.isEmpty else { return }
        task?.cancel()
        let currency = currency
        var components = URLComponents(string: "https://api.coingecko.com/api/v3/coins/markets")!
        components.queryItems = [
            URLQueryItem(name: "vs_currency", value: currency),
            URLQueryItem(name: "ids", value: wanted.sorted().joined(separator: ",")),
            URLQueryItem(name: "sparkline", value: "true"),
            URLQueryItem(name: "price_change_percentage", value: "24h")
        ]
        guard let url = components.url else { return }
        task = Task { [weak self] in
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
                self?.apply(rows)
            } catch {
                if !Task.isCancelled { self?.failed = true }
            }
        }
    }

    private func apply(_ rows: [[String: Any]]) {
        failed = rows.isEmpty
        for row in rows {
            guard let id = row["id"] as? String,
                  let price = (row["current_price"] as? NSNumber)?.doubleValue else { continue }
            let change = (row["price_change_percentage_24h_in_currency"] as? NSNumber)?.doubleValue
                ?? (row["price_change_percentage_24h"] as? NSNumber)?.doubleValue ?? 0
            quotes[id] = Quote(price: price, change24h: change)
            var list = history[id] ?? []
            if list.count < 4,
               let sparkline = (row["sparkline_in_7d"] as? [String: Any])?["price"] as? [NSNumber] {
                // Hourly prices of the last week: the last day starts the chart.
                list = sparkline.suffix(24).map(\.doubleValue)
            }
            list.append(price)
            if list.count > 48 { list.removeFirst(list.count - 48) }
            history[id] = list
            if logos[id] == nil, let image = (row["image"] as? String).flatMap(URL.init(string:)) {
                loadLogo(id, from: image)
            }
        }
    }

    private func loadLogo(_ id: String, from url: URL) {
        guard !loadingLogos.contains(id) else { return }
        loadingLogos.insert(id)
        Task { [weak self] in
            let data = try? await URLSession.shared.data(from: url).0
            guard let self else { return }
            self.loadingLogos.remove(id)
            if let data, let image = NSImage(data: data) { self.logos[id] = image }
        }
    }

    func formatted(_ price: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency.uppercased()
        formatter.locale = currency.lowercased() == "usd" ? Locale(identifier: "en_US") : Locale.current
        formatter.maximumFractionDigits = price >= 1000 ? 0 : (price >= 1 ? 2 : 4)
        return formatter.string(from: NSNumber(value: price)) ?? String(format: "%.2f", price)
    }

    /// Short form for tiles and the menu bar: $84.2k
    func compact(_ price: Double) -> String {
        let code = currency.lowercased()
        let number: String
        if price >= 10_000 { number = String(format: "%.1fk", price / 1000) }
        else if price >= 100 { number = String(format: "%.0f", price) }
        else { number = String(format: "%.2f", price) }
        switch code {
        case "usd": return "$" + number
        case "eur": return number + " €"
        default: return number + " " + code.uppercased()
        }
    }
}

// MARK: - Claude usage limits

/// The 5-hour and weekly usage of the Claude plan you are signed in to in Claude Code.
///
/// Reads Claude Code's own login from the keychain (macOS asks once whether Tact may)
/// and asks Anthropic for the current usage, the same way Claude Code's /usage does.
/// The login is never changed or refreshed here: if it has expired, Claude Code renews
/// it the next time you use it.
@MainActor
final class ClaudeUsageService: ObservableObject {
    static let shared = ClaudeUsageService()

    struct Window: Equatable, Codable {
        /// 0…1
        var used: Double
        var resetsAt: Date?
    }

    enum State: Equatable {
        case idle, loading, ready, notSignedIn, expired, failed
        /// Anthropic asked to wait before the next request.
        case rateLimited
    }

    /// The last numbers, kept between launches.
    private struct Saved: Codable {
        var fiveHour: Window?
        var weekly: Window?
        var updatedAt: Date
    }

    private static let savedKey = "claudeUsage.last"
    /// The usage endpoint allows very few requests: it is only the last resort,
    /// at most this often, when Claude Code has passed on nothing recent.
    private static let minimumInterval: TimeInterval = 1800
    private static let lastRequestKey = "claudeUsage.lastRequest"

    /// Where the numbers come from.
    enum Source: Equatable {
        /// Tact's status line in Claude Code, after every answer.
        case statusLine
        /// What Claude Code fetched for its own /usage.
        case claudeCode
        /// Tact asked Anthropic itself.
        case server
    }

    @Published private(set) var fiveHour: Window?
    @Published private(set) var weekly: Window?
    @Published private(set) var state: State = .idle
    @Published private(set) var updatedAt: Date?
    @Published private(set) var source: Source?
    /// Whether Tact's status line is set up in Claude Code.
    @Published private(set) var connection: ClaudeStatusLine.Status = .notConnected
    private var seenFiles: [String: Date] = [:]
    /// True while the numbers are an estimate from Claude Code's session files.
    @Published private(set) var estimated = false
    /// The last real reading (status line, /usage or Tact's own request).
    private var exact: (fiveHour: Window?, weekly: Window?, at: Date)?
    private let ledger = ClaudeTranscriptLedger()
    private var entries: [ClaudeTranscriptLedger.Entry] = []
    private var calibration = ClaudeCalibration.load()
    private var lastLedgerRead: Date?
    private var lastRequest: Date? {
        didSet { UserDefaults.standard.set(lastRequest, forKey: Self.lastRequestKey) }
    }

    private var timer: Timer?
    private var active = false
    private var task: Task<Void, Never>?
    /// While macOS asks about the keychain, no second question is started.
    private var readingLogin = false
    /// After a 429: no request before this (kept across launches, so restarting
    /// Tact doesn't ask again and make the wait longer).
    @Published private(set) var retryAfter: Date? {
        didSet { UserDefaults.standard.set(retryAfter, forKey: Self.retryKey) }
    }
    private static let retryKey = "claudeUsage.retryAfter"

    private init() {
        // Last time's numbers show right away; a launch doesn't need a request.
        if let data = UserDefaults.standard.data(forKey: Self.savedKey),
           let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            fiveHour = saved.fiveHour
            weekly = saved.weekly
            updatedAt = saved.updatedAt
            exact = (saved.fiveHour, saved.weekly, saved.updatedAt)
            state = .ready
        }
        if let date = UserDefaults.standard.object(forKey: Self.retryKey) as? Date, date > Date() {
            retryAfter = date
            if fiveHour == nil && weekly == nil { state = .rateLimited }
        }
        lastRequest = UserDefaults.standard.object(forKey: Self.lastRequestKey) as? Date
    }

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        timer?.invalidate()
        timer = nil
        guard value else { return }
        readLocal()
        refreshIfStale()
        // Reading the two small files is cheap; they only get parsed when they changed.
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !PowerState.shared.reduced else { return }
                self.readLocal()
                self.refreshIfStale()
            }
        }
    }

    /// Picks up what Claude Code passed on: the status line file, or its own /usage cache.
    func readLocal() {
        connection = ClaudeStatusLine.status()
        func changed(_ url: URL) -> Bool {
            let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
            guard let modified, seenFiles[url.path] != modified else { return false }
            seenFiles[url.path] = modified
            return true
        }
        var candidates: [(fiveHour: Window?, weekly: Window?, at: Date, source: Source)] = []
        if changed(ClaudeStatusLine.limitsURL), let read = ClaudeStatusLine.read() {
            candidates.append((read.fiveHour, read.weekly, read.at, .statusLine))
        }
        let claudeJSON = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
        if changed(claudeJSON), let read = ClaudeStatusLine.readClaudeCodeCache() {
            candidates.append((read.fiveHour, read.weekly, read.at, .claudeCode))
        }
        if let newest = candidates.max(by: { $0.at < $1.at }), newest.at > (exact?.at ?? .distantPast) {
            exact = (newest.fiveHour, newest.weekly, newest.at)
            source = newest.source
            save()
            // Learn from it once the session files are read up to now.
            readLedger(force: true)
        } else if Date().timeIntervalSince(lastLedgerRead ?? .distantPast) > 55 {
            readLedger(force: false)
        }
        present()
    }

    /// Reads what Claude Code added to its session files, learns from a new real reading, updates the numbers.
    private func readLedger(force: Bool) {
        lastLedgerRead = Date()
        ledger.update { [weak self] entries in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.entries = entries
                    if let exact = self.exact, exact.at > (self.calibration.at ?? .distantPast) {
                        ClaudeEstimate.calibrate(&self.calibration, entries: entries,
                                                 fiveHour: exact.fiveHour, weekly: exact.weekly, at: exact.at)
                    }
                    self.present()
                }
            }
        }
    }

    /// A fresh real reading as it is; after a few minutes, the estimate from the session files.
    private func present() {
        let now = Date()
        func current(_ window: Window?) -> Window? {
            // A window whose time ran out starts again at zero.
            guard let window else { return nil }
            if let reset = window.resetsAt, reset < now { return Window(used: 0, resetsAt: nil) }
            return window
        }
        let canEstimate = !entries.isEmpty && (calibration.fiveHourCapacity != nil || calibration.weeklyCapacity != nil)
        if let exact, now.timeIntervalSince(exact.at) < 300 || !canEstimate {
            fiveHour = current(exact.fiveHour)
            weekly = current(exact.weekly)
            updatedAt = exact.at
            estimated = false
            state = .ready
        } else if canEstimate {
            let estimate = ClaudeEstimate.estimate(calibration, entries: entries, now: now)
            fiveHour = estimate.fiveHour ?? current(exact?.fiveHour)
            weekly = estimate.weekly ?? current(exact?.weekly)
            updatedAt = now
            estimated = true
            state = .ready
        }
    }

    private func save() {
        guard let exact,
              let data = try? JSONEncoder().encode(Saved(fiveHour: exact.fiveHour, weekly: exact.weekly, updatedAt: exact.at)) else { return }
        UserDefaults.standard.set(data, forKey: Self.savedKey)
    }

    /// Sets up Tact's status line in Claude Code (see `ClaudeStatusLine`).
    func connectClaudeCode() throws {
        try ClaudeStatusLine.connect()
        readLocal()
    }

    func disconnectClaudeCode() throws {
        try ClaudeStatusLine.disconnect()
        readLocal()
    }

    /// The button: read what Claude Code passed on, and ask Anthropic only if that is old.
    func refreshNow() {
        readLocal()
        refreshIfStale()
    }

    private func refresh() {
        guard active, !readingLogin else { return }
        if let retryAfter, retryAfter > Date() { return }
        if let lastRequest, Date().timeIntervalSince(lastRequest) < Self.minimumInterval { return }
        // Videos for the website are recorded in demo mode: no personal login there.
        guard ProcessInfo.processInfo.environment["TACT_DEMO"] == nil else { return }
        readingLogin = true
        task?.cancel()
        task = Task { [weak self] in
            // Off the main thread: while macOS asks whether Tact may read the
            // keychain, the call waits for the answer, and Tact has to keep running.
            let login = await Task.detached(priority: .utility) { Self.readLogin() }.value
            guard let self else { return }
            self.readingLogin = false
            guard !Task.isCancelled else { return }
            guard let login else {
                usageLog.info("no Claude Code login found")
                self.state = .notSignedIn
                return
            }
            // The stored expiry is only a hint (Claude Code renews the login in the
            // background), so ask anyway: a 401 says for sure that it has expired.
            if self.fiveHour == nil { self.state = .loading }
            self.lastRequest = Date()
            var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
            request.setValue("Bearer \(login.token)", forHTTPHeaderField: "Authorization")
            request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 20
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let http = response as? HTTPURLResponse
                let status = http?.statusCode ?? 0
                if status == 429 {
                    // Wait as long as asked (five minutes if it doesn't say), keep the last numbers.
                    let wait = (http?.value(forHTTPHeaderField: "Retry-After")).flatMap(Double.init) ?? 300
                    self.retryAfter = Date().addingTimeInterval(max(wait, 60))
                    usageLog.info("usage request rate limited, next try in \(Int(max(wait, 60)), privacy: .public) s")
                    if self.fiveHour == nil && self.weekly == nil { self.state = .rateLimited }
                    return
                }
                guard status == 200 else {
                    // The answer's text says why (never contains the login).
                    let reason = String(decoding: data.prefix(300), as: UTF8.self)
                    usageLog.info("usage request failed: HTTP \(status, privacy: .public) \(reason, privacy: .public)")
                    if self.fiveHour == nil && self.weekly == nil { self.state = status == 401 ? .expired : .failed }
                    return
                }
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
                if json["five_hour"] == nil && json["seven_day"] == nil {
                    usageLog.info("usage answer without limits: \(json.keys.sorted().joined(separator: ","), privacy: .public)")
                }
                self.apply(json)
            } catch {
                usageLog.info("usage request error: \(error.localizedDescription, privacy: .public)")
                if !Task.isCancelled, self.fiveHour == nil, self.weekly == nil { self.state = .failed }
            }
        }
    }

    /// At launch and when a card opens: ask Anthropic only when nothing recent came from Claude Code.
    func refreshIfStale() {
        if let at = exact?.at, Date().timeIntervalSince(at) < Self.minimumInterval { return }
        // While Claude Code passes the limits on, its numbers are the ones that count.
        if connection == .connected, source == .statusLine { return }
        refresh()
    }

    private func apply(_ json: [String: Any]) {
        fiveHour = Self.window(json["five_hour"])
        weekly = Self.window(json["seven_day"])
        state = (fiveHour == nil && weekly == nil) ? .failed : .ready
        updatedAt = Date()
        source = .server
        retryAfter = nil
        if state == .ready {
            exact = (fiveHour, weekly, Date())
            save()
            readLedger(force: true)
        }
    }

    static func window(_ value: Any?) -> Window? {
        guard let dict = value as? [String: Any] else { return nil }
        let raw = (dict["utilization"] as? NSNumber)?.doubleValue ?? 0
        let reset = (dict["resets_at"] as? String).flatMap(parseDate)
        return Window(used: min(max(raw / 100, 0), 1), resetsAt: reset)
    }

    private static func parseDate(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    private struct Login {
        var token: String
        var expiresAt: Date?
    }

    /// Claude Code keeps its login as JSON in the keychain item "Claude Code-credentials"
    /// (on some setups in ~/.claude/.credentials.json instead).
    nonisolated private static func readLogin() -> Login? {
        // Claude Code writes the item with macOS's `security` tool, which may read it
        // back without asking. Tact itself would be asked again after every update.
        if let data = runSecurityTool(), let login = parse(data) { return login }
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/.credentials.json")
        if let data = try? Data(contentsOf: file), let login = parse(data) { return login }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return parse(data)
    }

    nonisolated private static func parse(_ data: Data) -> Login? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else { return nil }
        let expires = (oauth["expiresAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        return Login(token: token, expiresAt: expires)
    }

    nonisolated private static func runSecurityTool() -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.data(using: .utf8)
    }
}

// MARK: - Unread badges

/// The red badges apps put on their Dock icons (Discord, WhatsApp, Mail, …).
/// Read from the system Dock through the Accessibility API, which works even
/// while the system Dock is hidden.
@MainActor
final class BadgeService: ObservableObject {
    static let shared = BadgeService()

    struct Badge: Equatable, Identifiable {
        var id: String { path }
        var name: String
        var path: String
        var label: String

        /// The badge as a number, if it is one.
        var count: Int? { Int(label.filter(\.isNumber)) }
    }

    @Published private(set) var badges: [Badge] = []

    private var timer: Timer?

    private init() {}

    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard !PowerState.shared.reduced else { return }
                self?.refresh()
            }
        }
    }

    /// The badge of the app at `path`, if it has one.
    func label(forAppAt path: String) -> String? {
        badges.first { $0.path == path }?.label
    }

    func refresh() {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            if !badges.isEmpty { badges = [] }
            return
        }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        var result: [Badge] = []
        for list in children(of: app) where string(list, kAXRoleAttribute) == kAXListRole as String {
            for item in children(of: list) {
                guard let label = string(item, "AXStatusLabel"), !label.isEmpty else { continue }
                let name = string(item, kAXTitleAttribute) ?? ""
                var path = ""
                var url: CFTypeRef?
                if AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &url) == .success {
                    if let u = url as? URL { path = u.standardizedFileURL.path }
                    else if let u = url as? NSURL, let p = u.path { path = URL(fileURLWithPath: p).standardizedFileURL.path }
                }
                result.append(Badge(name: name, path: path, label: label))
            }
        }
        if result != badges { badges = result }
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}

// MARK: - Equalizer

/// Drives the equalizer widget. macOS gives apps no audio levels without asking
/// for audio recording, so this moves like music the way stole.cc does without an
/// analyser: a beat with bass, mids and highs that follows play and pause.
@MainActor
enum BeatModel {
    /// Band levels (0…1) for a moment in time. Low bands are bigger and slower.
    static func levels(bands: Int, at date: Date, playing: Bool, seed: Int = 0) -> [Double] {
        guard playing else { return Array(repeating: 0.04, count: bands) }
        let t = date.timeIntervalSinceReferenceDate
        let bpm = 112.0
        let beat = t * bpm / 60
        let phase = beat - beat.rounded(.down)
        let kick = pow(max(0, 1 - phase * 3.2), 2)
        return (0..<bands).map { i in
            let x = Double(i) / Double(max(bands - 1, 1))
            let s = Double(i * 7 + seed * 13)
            let wobble = 0.5 + 0.5 * sin(t * (2.1 + x * 5.3) + s)
            let shimmer = 0.5 + 0.5 * sin(t * (9.0 + x * 11.0) + s * 1.7)
            let body = (1 - x) * (0.35 + 0.55 * kick) + x * 0.25 * shimmer
            let level = 0.12 + body * 0.7 + wobble * 0.22 * (0.4 + x * 0.6)
            return min(1, max(0.05, level))
        }
    }
}
