import Foundation

/// Estimates the Claude plan limits between real readings, from what Claude Code
/// writes to ~/.claude/projects: every answer there carries its token counts. They
/// are weighted by model and kind (roughly what they cost), summed over the 5-hour
/// and the weekly window, and divided by how much a full window held the last time
/// a real reading came in (the status line, /usage or Tact's own request).
///
/// Chats on claude.ai are not in these files, so heavy chatting makes the estimate low.
final class ClaudeTranscriptLedger: @unchecked Sendable {
    struct Entry {
        var date: Date
        var cost: Double
    }

    private let queue = DispatchQueue(label: "app.tact.claude-ledger", qos: .utility)
    private var entries: [Entry] = []
    private var seen: [String: Date] = [:]
    private var offsets: [String: UInt64] = [:]
    private var remainders: [String: Data] = [:]

    static let keep: TimeInterval = 8 * 24 * 3600

    /// Reads what was added since the last call, then hands back all entries (oldest first).
    func update(_ done: @escaping @Sendable ([Entry]) -> Void) {
        queue.async {
            self.scan()
            let snapshot = self.entries
            done(snapshot)
        }
    }

    private func scan() {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        let horizon = Date().addingTimeInterval(-Self.keep)
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { return }
        var added = false
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            guard let modified = values?.contentModificationDate, modified > horizon,
                  let size = values?.fileSize else { continue }
            let path = url.path
            var offset = offsets[path] ?? 0
            if UInt64(size) < offset { offset = 0; remainders[path] = nil }
            guard UInt64(size) > offset, let handle = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? handle.close() }
            try? handle.seek(toOffset: offset)
            guard let chunk = try? handle.readToEnd() else { continue }
            offsets[path] = offset + UInt64(chunk.count)
            var data = (remainders[path] ?? Data()) + chunk
            // Keep an unfinished last line for next time.
            if let lastNewline = data.lastIndex(of: 0x0A) {
                remainders[path] = data.count > lastNewline + 1 ? data.subdata(in: (lastNewline + 1)..<data.count) : nil
                data = data.subdata(in: data.startIndex..<(lastNewline + 1))
            } else {
                remainders[path] = data
                continue
            }
            for line in data.split(separator: 0x0A) where line.count > 40 {
                if let entry = Self.entry(from: line, seen: &seen) {
                    if entry.date > horizon { entries.append(entry); added = true }
                }
            }
        }
        if added { entries.sort { $0.date < $1.date } }
        entries.removeAll { $0.date < horizon }
        seen = seen.filter { $0.value > horizon }
    }

    private static let usageMarker = Data("\"usage\"".utf8)
    private static let assistantMarker = Data("\"assistant\"".utf8)

    private static func entry(from line: Data, seen: inout [String: Date]) -> Entry? {
        guard line.range(of: usageMarker) != nil, line.range(of: assistantMarker) != nil,
              let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              json["type"] as? String == "assistant",
              let message = json["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any],
              let stamp = json["timestamp"] as? String,
              let date = parse(stamp) else { return nil }
        // One answer is often written as several lines; count it once.
        let id = (message["id"] as? String) ?? (json["uuid"] as? String) ?? stamp
        guard seen[id] == nil else { return nil }
        seen[id] = date
        func n(_ key: String) -> Double { (usage[key] as? NSNumber)?.doubleValue ?? 0 }
        let model = (message["model"] as? String ?? "").lowercased()
        let weight: Double = model.contains("haiku") ? 1.0 / 3 : model.contains("sonnet") ? 1 : model.contains("synthetic") ? 0 : 5.0 / 3
        // Per million tokens, Sonnet = 3 in, 15 out, 3.75 cache write, 0.3 cache read.
        let cost = weight * (n("input_tokens") * 3 + n("output_tokens") * 15
            + n("cache_creation_input_tokens") * 3.75 + n("cache_read_input_tokens") * 0.3) / 1_000_000
        return cost > 0 ? Entry(date: date, cost: cost) : nil
    }

    private static func parse(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}

/// What a full window held at the last real reading, and when the windows reset.
struct ClaudeCalibration: Codable, Equatable {
    var fiveHourCapacity: Double?
    var weeklyCapacity: Double?
    var fiveHourReset: Date?
    var weeklyReset: Date?
    var at: Date?

    private static let key = "claudeUsage.calibration"

    static func load() -> ClaudeCalibration {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(ClaudeCalibration.self, from: data) else { return ClaudeCalibration() }
        return value
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

enum ClaudeEstimate {
    static let fiveHours: TimeInterval = 5 * 3600
    static let week: TimeInterval = 7 * 24 * 3600

    static func cost(_ entries: [ClaudeTranscriptLedger.Entry], from start: Date, to end: Date) -> Double {
        entries.lazy.filter { $0.date >= start && $0.date <= end }.reduce(0) { $0 + $1.cost }
    }

    /// The 5-hour window running at `now`: it starts with the first answer after the
    /// last one ran out.
    static func fiveHourWindow(_ entries: [ClaudeTranscriptLedger.Entry], knownReset: Date?, now: Date) -> (start: Date, reset: Date)? {
        guard var reset = knownReset else { return nil }
        if now < reset { return (reset.addingTimeInterval(-fiveHours), reset) }
        while let first = entries.first(where: { $0.date >= reset }) {
            let next = first.date.addingTimeInterval(fiveHours)
            if now < next { return (first.date, next) }
            reset = next
        }
        return nil
    }

    static func weeklyWindow(knownReset: Date?, now: Date) -> (start: Date, reset: Date)? {
        guard var reset = knownReset else { return nil }
        while reset <= now { reset = reset.addingTimeInterval(week) }
        return (reset.addingTimeInterval(-week), reset)
    }

    /// Learns from a real reading how much a full window holds.
    static func calibrate(_ calibration: inout ClaudeCalibration, entries: [ClaudeTranscriptLedger.Entry],
                          fiveHour: ClaudeUsageService.Window?, weekly: ClaudeUsageService.Window?, at: Date) {
        func blend(_ old: Double?, _ new: Double) -> Double { old.map { $0 * 0.4 + new * 0.6 } ?? new }
        if let five = fiveHour, let reset = five.resetsAt {
            calibration.fiveHourReset = reset
            let used = cost(entries, from: reset.addingTimeInterval(-fiveHours), to: at)
            if five.used >= 0.08, used > 0 { calibration.fiveHourCapacity = blend(calibration.fiveHourCapacity, used / five.used) }
        }
        if let week = weekly, let reset = week.resetsAt {
            calibration.weeklyReset = reset
            let used = cost(entries, from: reset.addingTimeInterval(-Self.week), to: at)
            if week.used >= 0.05, used > 0 { calibration.weeklyCapacity = blend(calibration.weeklyCapacity, used / week.used) }
        }
        calibration.at = at
        calibration.save()
    }

    static func estimate(_ calibration: ClaudeCalibration, entries: [ClaudeTranscriptLedger.Entry], now: Date)
        -> (fiveHour: ClaudeUsageService.Window?, weekly: ClaudeUsageService.Window?) {
        var five: ClaudeUsageService.Window?
        if let capacity = calibration.fiveHourCapacity, capacity > 0 {
            if let window = fiveHourWindow(entries, knownReset: calibration.fiveHourReset, now: now) {
                let used = cost(entries, from: window.start, to: now) / capacity
                five = ClaudeUsageService.Window(used: min(max(used, 0), 1), resetsAt: window.reset)
            } else {
                five = ClaudeUsageService.Window(used: 0, resetsAt: nil)
            }
        }
        var week: ClaudeUsageService.Window?
        if let capacity = calibration.weeklyCapacity, capacity > 0,
           let window = weeklyWindow(knownReset: calibration.weeklyReset, now: now) {
            let used = cost(entries, from: window.start, to: now) / capacity
            week = ClaudeUsageService.Window(used: min(max(used, 0), 1), resetsAt: window.reset)
        }
        return (five, week)
    }
}
