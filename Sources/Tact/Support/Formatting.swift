import AppKit
import SwiftUI

/// Date and time formatting used across widgets.
@MainActor
enum Fmt {
    private static var cache: [String: DateFormatter] = [:]

    private static func formatter(_ pattern: String, template: Bool) -> DateFormatter {
        let key = (template ? "t:" : "p:") + pattern
        if let cached = cache[key] { return cached }
        let f = DateFormatter()
        f.locale = Locale.current
        if template {
            f.setLocalizedDateFormatFromTemplate(pattern)
        } else {
            f.dateFormat = pattern
        }
        cache[key] = f
        return f
    }

    static var systemUses24h: Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: Locale.current) ?? ""
        return !format.contains("a")
    }

    /// "21:43" / "9:43" – without AM/PM, like Apple's clock widgets.
    static func clock(_ date: Date, seconds: Bool, h24: Bool?) -> String {
        let use24 = h24 ?? systemUses24h
        let pattern = use24 ? (seconds ? "HH:mm:ss" : "HH:mm") : (seconds ? "h:mm:ss" : "h:mm")
        return formatter(pattern, template: false).string(from: date)
    }

    static func time(_ date: Date) -> String { formatter("jmm", template: true).string(from: date) }
    static func weekday(_ date: Date) -> String { formatter("EEEE", template: true).string(from: date) }
    static func shortWeekday(_ date: Date) -> String { formatter("EEE", template: true).string(from: date) }
    static func longDate(_ date: Date) -> String { formatter("dMMMM", template: true).string(from: date) }
    static func dayMonth(_ date: Date) -> String { formatter("dMMM", template: true).string(from: date) }

    /// "3:07" or "1:02:03"
    static func duration(_ seconds: Double) -> String {
        let total = max(0, whole(seconds.rounded(.down)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    /// "12m", "1h 5m", "now"
    static func shortCountdown(to date: Date, from now: Date) -> String {
        let minutes = whole((date.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return "now" }
        if minutes < 60 { return "\(minutes)m" }
        let h = minutes / 60
        let m = minutes % 60
        // From a day on, days and hours read better than "44h 5m".
        if h >= 24 {
            let d = h / 24, rest = h % 24
            return d >= 3 || rest == 0 ? "\(d)d" : "\(d)d \(rest)h"
        }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    static func timeRange(_ start: Date, _ end: Date) -> String {
        "\(time(start)) – \(time(end))"
    }

    /// "In 12 min", "Now · 20 min left", "Tomorrow, 09:00"
    static func relative(_ event: CalendarEventInfo, now: Date) -> String {
        if event.isOngoing(at: now) {
            let left = whole((event.end.timeIntervalSince(now) / 60).rounded(.up))
            return "Now · \(left) min left"
        }
        let minutes = whole((event.start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes < 60 { return "In \(max(minutes, 1)) min" }
        if Calendar.current.isDateInToday(event.start) {
            let h = minutes / 60
            let m = minutes % 60
            return m == 0 ? "In \(h) h" : "In \(h) h \(m) min"
        }
        if Calendar.current.isDateInTomorrow(event.start) { return "Tomorrow, \(time(event.start))" }
        return "\(shortWeekday(event.start)), \(time(event.start))"
    }

    static func timer(_ seconds: TimeInterval) -> String {
        let total = max(0, whole(seconds.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// `Int(…)` ends the app when a number is endless or far too large. This does not.
    static func whole(_ value: Double) -> Int { Int(Outside.number(value, in: -1e12...1e12, else: 0)) }

    static func truncate(_ text: String, to length: Int) -> String {
        guard length > 1, text.count > length else { return text }
        return String(text.prefix(length - 1)) + "…"
    }
}

/// The short text and symbol a widget shows in the menu bar.
@MainActor
enum CompactText {
    static func symbol(for widget: WidgetInstance) -> String {
        switch widget.kind {
        case .nowPlaying, .turntable:
            return NowPlayingService.shared.info?.isPlaying == true ? "music.note" : "pause.circle"
        case .battery:
            return BatteryService.shared.symbol
        case .volume:
            return VolumeService.shared.muted ? "speaker.slash" : widget.kind.symbol
        case .weather:
            if let report = WeatherService.shared.report {
                return WeatherService.describe(report.code, day: report.isDay).symbol
            }
            return widget.kind.symbol
        default:
            return widget.kind.symbol
        }
    }

    static func text(for widget: WidgetInstance, maxLength: Int, now: Date = Date()) -> String {
        let text: String
        switch widget.kind {
        case .nowPlaying, .turntable:
            if let info = NowPlayingService.shared.info {
                text = info.artist.isEmpty ? info.title : "\(info.title) – \(info.artist)"
            } else {
                text = ""
            }
        case .lyrics:
            text = LyricsService.shared.current ?? NowPlayingService.shared.info?.title ?? ""
        case .clock, .bigClock, .wallClock:
            text = "\(Fmt.shortWeekday(now)) \(Fmt.clock(now, seconds: widget.options.clockSeconds ?? false, h24: widget.options.clock24h))"
        case .nextEvent:
            if let event = CalendarService.shared.next(after: now) {
                let when = event.isOngoing(at: now) ? "now" : Fmt.shortCountdown(to: event.start, from: now)
                text = "\(event.title) · \(when)"
            } else {
                text = ""
            }
        case .battery:
            let battery = BatteryService.shared
            text = battery.hasBattery ? "\(Int((battery.level * 100).rounded()))%" : ""
        case .focusTimer:
            let timer = FocusTimerService.shared
            text = timer.isIdle ? "" : Fmt.timer(timer.remaining(at: now))
        case .note:
            let first = (widget.options.noteText ?? "").split(separator: "\n").first.map(String.init) ?? ""
            text = first
        case .crypto:
            let id = widget.options.cryptoCoins?.first ?? "bitcoin"
            if let quote = CryptoService.shared.quotes[id] {
                text = "\(CryptoService.ticker(id)) \(CryptoService.shared.compact(quote.price))"
            } else {
                text = CryptoService.ticker(id)
            }
        case .claudeUsage:
            let usage = ClaudeUsageService.shared
            if let five = usage.fiveHour {
                let week = usage.weekly.map { " · W \(Int(($0.used * 100).rounded()))%" } ?? ""
                text = "5h \(Int((five.used * 100).rounded()))%" + week
            } else {
                text = ""
            }
        case .unread:
            let total = BadgeService.shared.badges.compactMap(\.count).reduce(0, +)
            text = total > 0 ? "\(total)" : ""
        case .equalizer, .clipboard, .habitat, .sculpture:
            text = ""
        case .weather:
            if let report = WeatherService.shared.report {
                text = "\(Int(report.temperature.rounded()))° \(report.place)"
            } else {
                text = ""
            }
        case .fileShelf:
            let count = widget.options.shelfFiles?.count ?? 0
            text = count > 0 ? "\(count)" : ""
        case .system:
            let stats = SystemStatsService.shared
            text = "CPU \(Int((stats.cpu * 100).rounded()))% · RAM \(Int((stats.memory * 100).rounded()))%"
        case .volume:
            let volume = VolumeService.shared
            text = volume.muted ? "Muted" : "\(Int((volume.volume * 100).rounded()))%"
        }
        return Fmt.truncate(text, to: maxLength)
    }
}

/// The Tact mark: a dot resting on a line. Drawn as a template image for the menu bar.
@MainActor
enum TactGlyph {
    static func image(size: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            NSColor.black.setFill()
            let lineHeight = rect.height * 0.12
            let lineY = rect.height * 0.22
            let line = NSBezierPath(
                roundedRect: NSRect(x: rect.width * 0.12, y: lineY, width: rect.width * 0.76, height: lineHeight),
                xRadius: lineHeight / 2,
                yRadius: lineHeight / 2
            )
            line.fill()
            let diameter = rect.width * 0.38
            let dot = NSBezierPath(ovalIn: NSRect(
                x: rect.width * 0.56 - diameter / 2,
                y: lineY + lineHeight + rect.height * 0.04,
                width: diameter,
                height: diameter
            ))
            dot.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// Real app icons for the Dock preview in the editor.
@MainActor
enum PreviewIcons {
    static let dockApps: [NSImage] = [
        "/System/Library/CoreServices/Finder.app",
        "/Applications/Safari.app",
        "/System/Applications/Mail.app",
        "/System/Applications/Music.app",
        "/System/Applications/Calendar.app",
        "/System/Applications/System Settings.app"
    ].map { NSWorkspace.shared.icon(forFile: $0) }
}

// MARK: - Environment

private struct TactStyleKey: EnvironmentKey {
    static let defaultValue = ResolvedStyle.macOS
}

private struct TactPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside the Tact window's previews: animations stay still there to save power.
    var tactPreview: Bool {
        get { self[TactPreviewKey.self] }
        set { self[TactPreviewKey.self] = newValue }
    }

    /// The resolved style of the widget being drawn.
    var tactStyle: ResolvedStyle {
        get { self[TactStyleKey.self] }
        set { self[TactStyleKey.self] = newValue }
    }
}

extension View {
    /// Injects every shared Tact object. Used at the root of each hosting view.
    @MainActor
    func withTactEnvironment() -> some View {
        self
            .environmentObject(TactModel.shared)
            .environmentObject(NowPlayingService.shared)
            .environmentObject(CalendarService.shared)
            .environmentObject(BatteryService.shared)
            .environmentObject(FocusTimerService.shared)
            .environmentObject(FontLibrary.shared)
            .environmentObject(WallpaperProvider.shared)
            .environmentObject(DockAppsService.shared)
            .environmentObject(CryptoService.shared)
            .environmentObject(ClaudeUsageService.shared)
            .environmentObject(BadgeService.shared)
            .environmentObject(WeatherService.shared)
            .environmentObject(ClipboardService.shared)
            .environmentObject(SystemStatsService.shared)
            .environmentObject(VolumeService.shared)
    }
}
