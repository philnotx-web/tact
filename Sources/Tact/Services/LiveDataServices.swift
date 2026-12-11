import AppKit
import ApplicationServices
import Security

// MARK: - Crypto prices

/// Prices from CoinGecko's free public API (no account needed), every 90 seconds.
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
        ("dogecoin", "DOGE", "Dogecoin"),
        ("cardano", "ADA", "Cardano")
    ]

    static func ticker(_ id: String) -> String { coins.first { $0.id == id }?.ticker ?? id.uppercased() }
    static func name(_ id: String) -> String { coins.first { $0.id == id }?.name ?? id.capitalized }

    @Published private(set) var quotes: [String: Quote] = [:]
    /// Recent prices per coin for the little chart, oldest first.
    @Published private(set) var history: [String: [Double]] = [:]
    @Published private(set) var currency = "eur"
    @Published private(set) var failed = false

    private var wanted: Set<String> = []
    private var timer: Timer?
    private var task: Task<Void, Never>?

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
        let ids = wanted.sorted().joined(separator: ",")
        let currency = currency
        var components = URLComponents(string: "https://api.coingecko.com/api/v3/simple/price")!
        components.queryItems = [
            URLQueryItem(name: "ids", value: ids),
            URLQueryItem(name: "vs_currencies", value: currency),
            URLQueryItem(name: "include_24hr_change", value: "true")
        ]
        guard let url = components.url else { return }
        task = Task { [weak self] in
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let json = try JSONSerialization.jsonObject(with: data) as? [String: [String: Double]] ?? [:]
                var result: [String: Quote] = [:]
                for (id, values) in json {
                    guard let price = values[currency] else { continue }
                    result[id] = Quote(price: price, change24h: values["\(currency)_24h_change"] ?? 0)
                }
                self?.apply(result)
            } catch {
                if !Task.isCancelled { self?.failed = true }
            }
        }
    }

    private func apply(_ result: [String: Quote]) {
        failed = result.isEmpty
        guard !result.isEmpty else { return }
        quotes.merge(result) { $1 }
        for (id, quote) in result {
            var list = history[id] ?? []
            list.append(quote.price)
            if list.count > 40 { list.removeFirst(list.count - 40) }
            history[id] = list
        }
    }

    func formatted(_ price: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency.uppercased()
        formatter.maximumFractionDigits = price >= 1000 ? 0 : (price >= 1 ? 2 : 4)
        return formatter.string(from: NSNumber(value: price)) ?? String(format: "%.2f", price)
    }

    /// Short form for tiles and the menu bar: 84.2k €
    func compact(_ price: Double) -> String {
        let symbol = currency.lowercased() == "usd" ? "$" : (currency.lowercased() == "eur" ? "€" : currency.uppercased())
        if price >= 10_000 { return String(format: "%.1fk %@", price / 1000, symbol) }
        if price >= 100 { return String(format: "%.0f %@", price, symbol) }
        return String(format: "%.2f %@", price, symbol)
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

    struct Window: Equatable {
        /// 0…1
        var used: Double
        var resetsAt: Date?
    }

    enum State: Equatable {
        case idle, loading, ready, notSignedIn, expired, failed
    }

    @Published private(set) var fiveHour: Window?
    @Published private(set) var weekly: Window?
    @Published private(set) var state: State = .idle
    @Published private(set) var updatedAt: Date?

    private var timer: Timer?
    private var active = false
    private var task: Task<Void, Never>?

    private init() {}

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        timer?.invalidate()
        timer = nil
        guard value else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        guard active else { return }
        guard let login = Self.readLogin() else {
            state = .notSignedIn
            return
        }
        if let expires = login.expiresAt, expires < Date() {
            state = .expired
            return
        }
        if fiveHour == nil { state = .loading }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        request.setValue("Bearer \(login.token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        task?.cancel()
        task = Task { [weak self] in
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 else {
                    self?.state = status == 401 ? .expired : .failed
                    return
                }
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
                self?.apply(json)
            } catch {
                if !Task.isCancelled { self?.state = .failed }
            }
        }
    }

    private func apply(_ json: [String: Any]) {
        fiveHour = Self.window(json["five_hour"])
        weekly = Self.window(json["seven_day"])
        state = (fiveHour == nil && weekly == nil) ? .failed : .ready
        updatedAt = Date()
    }

    private static func window(_ value: Any?) -> Window? {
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

    /// Claude Code keeps its login as JSON in the keychain item "Claude Code-credentials".
    private static func readLogin() -> Login? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else { return nil }
        let expires = (oauth["expiresAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        return Login(token: token, expiresAt: expires)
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
