import Foundation

/// Claude Code hands its status line the plan limits after every answer
/// (`rate_limits.five_hour` and `.seven_day`, for Pro, Max and Ultra). Tact's
/// status line script keeps just those in a small file that Tact reads, so the
/// Claude Limits widget needs no requests of its own and is never rate limited.
///
/// Connecting adds `statusLine` to ~/.claude/settings.json, and only when you
/// click Connect. An existing status line of your own is never replaced.
@MainActor
enum ClaudeStatusLine {
    enum Status: Equatable {
        case connected
        /// You have a status line of your own; Tact leaves it alone.
        case otherStatusLine
        case notConnected
    }

    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Tact")
    }
    static var scriptURL: URL { folder.appendingPathComponent("claude-statusline.sh") }
    static var limitsURL: URL { folder.appendingPathComponent("claude-limits.json") }
    /// The file itself, if it is a link into a folder of dotfiles: writing would replace the link.
    private static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json").resolvingSymlinksInPath()
    }

    private static let script = """
    #!/bin/sh
    # Written by Tact. Claude Code runs this after each answer and passes its status as JSON.
    # It keeps only the plan limits (5 hours, 7 days) for Tact's Claude Limits widget,
    # then prints the model and both limits as the status line.
    dir="$HOME/Library/Application Support/Tact"
    mkdir -p "$dir"
    status=$(cat)
    limits=$(printf '%s' "$status" | /usr/bin/plutil -extract rate_limits json -o - - 2>/dev/null)
    if [ -n "$limits" ]; then
      printf '%s' "$limits" > "$dir/claude-limits.json.$$" && mv -f "$dir/claude-limits.json.$$" "$dir/claude-limits.json"
    fi
    line=$(printf '%s' "$status" | /usr/bin/plutil -extract model.display_name raw -o - - 2>/dev/null)
    five=$(printf '%s' "$limits" | /usr/bin/plutil -extract five_hour.used_percentage raw -o - - 2>/dev/null)
    week=$(printf '%s' "$limits" | /usr/bin/plutil -extract seven_day.used_percentage raw -o - - 2>/dev/null)
    [ -n "$five" ] && line="$line  ·  5h $(printf '%.0f' "$five")%"
    [ -n "$week" ] && line="$line  ·  week $(printf '%.0f' "$week")%"
    printf '%s\\n' "$line"

    """

    private static var command: String { "/bin/sh '" + scriptURL.path.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    private static func settings() -> [String: Any]? {
        guard let data = try? Data(contentsOf: settingsURL) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func status() -> Status {
        guard let statusLine = settings()?["statusLine"] as? [String: Any] else { return .notConnected }
        return (statusLine["command"] as? String)?.contains("claude-statusline.sh") == true ? .connected : .otherStatusLine
    }

    enum Problem: LocalizedError {
        case unreadableSettings, ownStatusLine
        var errorDescription: String? {
            switch self {
            case .unreadableSettings: return "Tact couldn't read ~/.claude/settings.json."
            case .ownStatusLine: return "Claude Code already has a status line of yours. Tact leaves it alone."
            }
        }
    }

    /// Writes the script and points Claude Code's status line at it. A copy of the
    /// settings as they were is kept next to them (settings.json.before-tact).
    static func connect() throws {
        guard var settings = settings() else { throw Problem.unreadableSettings }
        if status() == .otherStatusLine { throw Problem.ownStatusLine }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: settingsURL.path) {
            let backup = settingsURL.deletingLastPathComponent().appendingPathComponent("settings.json.before-tact")
            try? FileManager.default.removeItem(at: backup)
            try FileManager.default.copyItem(at: settingsURL, to: backup)
        }
        settings["statusLine"] = ["type": "command", "command": command, "padding": 0]
        try write(settings)
    }

    /// Takes Tact's status line out again (only if it is Tact's).
    static func disconnect() throws {
        guard status() == .connected, var settings = settings() else { return }
        settings.removeValue(forKey: "statusLine")
        try write(settings)
    }

    private static func write(_ settings: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: settingsURL, options: .atomic)
    }

    /// The limits Claude Code last passed on, and when.
    static func read() -> (fiveHour: ClaudeUsageService.Window?, weekly: ClaudeUsageService.Window?, at: Date)? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: limitsURL.path),
              let modified = attributes[.modificationDate] as? Date,
              let data = try? Data(contentsOf: limitsURL),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return (window(json["five_hour"]), window(json["seven_day"]), modified)
    }

    /// Claude Code leaves out a window that has not started: then nothing is used yet.
    private static func window(_ value: Any?) -> ClaudeUsageService.Window {
        guard let dict = value as? [String: Any] else { return ClaudeUsageService.Window(used: 0, resetsAt: nil) }
        let percent = (dict["used_percentage"] as? NSNumber)?.doubleValue ?? 0
        let reset = (dict["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        return ClaudeUsageService.Window(used: min(max(percent / 100, 0), 1), resetsAt: reset)
    }

    /// What Claude Code itself last fetched for /usage (kept in ~/.claude.json).
    static func readClaudeCodeCache() -> (fiveHour: ClaudeUsageService.Window?, weekly: ClaudeUsageService.Window?, at: Date)? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: url),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cache = json["cachedUsageUtilization"] as? [String: Any],
              let fetched = (cache["fetchedAtMs"] as? NSNumber)?.doubleValue,
              let usage = cache["utilization"] as? [String: Any],
              fetched > 0 else { return nil }
        return (ClaudeUsageService.window(usage["five_hour"]), ClaudeUsageService.window(usage["seven_day"]),
                Date(timeIntervalSince1970: fetched / 1000))
    }
}

/// The limits the Claude app notes for its own usage card, now and then: percentages and
/// the time, no reset times. Nothing else is read from the app's folder.
enum ClaudeAppHistory {
    static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude/plan-usage-history.json")
    }

    static func read() -> (fiveHour: ClaudeUsageService.Window?, weekly: ClaudeUsageService.Window?, at: Date)? {
        guard let data = try? Data(contentsOf: url),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let last = (json["samples"] as? [[String: Any]])?.last,
              let time = (last["t"] as? NSNumber)?.doubleValue,
              let used = last["u"] as? [String: Any] else { return nil }
        func window(_ key: String) -> ClaudeUsageService.Window? {
            (used[key] as? NSNumber).map { ClaudeUsageService.Window(used: min(max($0.doubleValue / 100, 0), 1), resetsAt: nil) }
        }
        let five = window("fh"), week = window("sd")
        guard five != nil || week != nil else { return nil }
        return (five, week, Date(timeIntervalSince1970: time / 1000))
    }
}
