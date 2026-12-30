import AppKit
import ImageIO

/// Checks what comes from outside (the song a web page reports, an invitation in your
/// calendar, an answer from the web) before the rest of Tact works with it.
enum Outside {
    /// Long enough for every real title. Counted in code points: a single letter can carry
    /// thousands of accents.
    static func text(_ text: String, limit: Int = 500) -> String {
        let points = text.unicodeScalars
        guard let end = points.index(points.startIndex, offsetBy: limit, limitedBy: points.endIndex), end < points.endIndex else { return text }
        return String(points[..<end])
    }

    /// How long something lasts, in seconds. 0 means unknown, as for a live stream: web
    /// pages may give it an endless length.
    static func length(_ seconds: Double?) -> Double {
        guard let seconds, seconds.isFinite, seconds > 0, seconds < 30 * 86_400 else { return 0 }
        return seconds
    }

    /// A number within bounds; `fallback` if it is none.
    static func number(_ value: Double?, in range: ClosedRange<Double>, else fallback: Double) -> Double {
        guard let value, value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// A picture of a sensible size. Larger ones are scaled down while they are read, so a
    /// small file that unfolds into a giant picture does not fill the memory.
    static func picture(_ data: Data, side: Int = 3000) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (facts[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (facts[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0 else { return nil }
        if max(width, height) <= side { return NSImage(data: data) }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: side]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            .map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
    }

    // MARK: Links in invitations

    private static let meetingHosts = ["zoom.us", "zoom.com", "zoomgov.com", "meet.google.com", "teams.microsoft.com", "teams.live.com",
                                       "teams.microsoft.us", "webex.com", "facetime.apple.com", "whereby.com", "meet.jit.si",
                                       "gotomeeting.com", "goto.com", "bluejeans.com", "chime.aws"]
    /// What the meeting apps themselves register.
    private static let meetingSchemes: Set<String> = ["zoommtg", "zoomus", "msteams", "webex", "webexteams", "wbx", "facetime", "facetime-audio"]

    /// Anyone can put an event into your calendar by inviting you. So only web pages and
    /// meeting apps open from there: no files, no network drives, no other apps.
    static func link(_ url: URL?) -> URL? {
        guard let url, let scheme = url.scheme?.lowercased() else { return nil }
        if meetingSchemes.contains(scheme) { return url }
        guard scheme == "https" || scheme == "http", url.host?.isEmpty == false else { return nil }
        return url
    }

    /// Really one of the meeting services, not just an address that has "zoom" in it.
    static func isMeeting(_ url: URL) -> Bool {
        if meetingSchemes.contains(url.scheme?.lowercased() ?? "") { return true }
        guard let host = url.host?.lowercased() else { return false }
        return meetingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
