import AppKit
import EventKit
import Combine

struct CalendarEventInfo: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let location: String?
    let color: RGBA
    let url: URL?

    func isOngoing(at now: Date) -> Bool { start <= now && now < end }
}

extension CalendarEventInfo {
    init(event: EKEvent) {
        let start: Date = event.startDate ?? Date()
        let end: Date = event.endDate ?? start
        let identifier: String = event.eventIdentifier ?? UUID().uuidString
        self.init(
            id: "\(identifier)-\(start.timeIntervalSince1970)",
            title: event.title ?? "Untitled",
            start: start,
            end: end,
            location: event.location,
            color: RGBA(event.calendar?.color ?? NSColor.systemBlue),
            url: event.url ?? CalendarEventInfo.detectMeetingURL(in: [event.location, event.notes])
        )
    }

    /// Finds a meeting link (Zoom, Meet, Teams, Webex, FaceTime) in free text.
    static func detectMeetingURL(in texts: [String?]) -> URL? {
        let joined = texts.compactMap { $0 }.joined(separator: " ")
        guard !joined.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(joined.startIndex..<joined.endIndex, in: joined)
        let urls = detector.matches(in: joined, options: [], range: range).compactMap { $0.url }
        let meeting = urls.first { url in
            let host = url.host ?? ""
            return host.contains("zoom") || host.contains("meet.google") || host.contains("teams")
                || host.contains("webex") || host.contains("facetime")
        }
        return meeting ?? urls.first
    }
}

enum CalendarAccess: Equatable {
    case notDetermined, granted, denied, unavailable

    var title: String {
        switch self {
        case .notDetermined: return "Not requested yet"
        case .granted: return "Allowed"
        case .denied: return "Not allowed"
        case .unavailable: return "Needs the app bundle (build with build.sh)"
        }
    }
}

@MainActor
final class CalendarService: ObservableObject {
    static let shared = CalendarService()

    @Published private(set) var access: CalendarAccess = .notDetermined
    @Published private(set) var events: [CalendarEventInfo] = []

    private let store = EKEventStore()
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    /// Without a usage description macOS would terminate the app on access,
    /// so calendar features stay off when Tact runs outside its bundle.
    private var hasUsageDescription: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
    }

    func start() {
        if DemoStage.isOn { return refresh() }
        updateAccess()
        NotificationCenter.default.publisher(for: .EKEventStoreChanged, object: store)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    private func updateAccess() {
        guard hasUsageDescription else {
            access = .unavailable
            return
        }
        let status = EKEventStore.authorizationStatus(for: .event)
        let next: CalendarAccess
        switch status {
        case .fullAccess: next = .granted
        case .notDetermined: next = .notDetermined
        default: next = .denied
        }
        if next != access { access = next }
    }

    func requestAccess() {
        guard hasUsageDescription else {
            access = .unavailable
            return
        }
        store.requestFullAccessToEvents { [weak self] _, _ in
            guard let service = self else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    service.updateAccess()
                    service.refresh()
                }
            }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func refresh() {
        if DemoStage.isOn {
            access = .granted
            if events != DemoStage.events { events = DemoStage.events }
            return
        }
        updateAccess()
        guard access == .granted else {
            if !events.isEmpty { events = [] }
            return
        }
        let now = Date()
        let predicate = store.predicateForEvents(
            withStart: now.addingTimeInterval(-6 * 3600),
            end: now.addingTimeInterval(36 * 3600),
            calendars: nil
        )
        let found = store.events(matching: predicate)
            .filter { !$0.isAllDay && ($0.endDate ?? now) > now }
            .sorted { ($0.startDate ?? now) < ($1.startDate ?? now) }
            .prefix(8)
            .map { CalendarEventInfo(event: $0) }
        let list = Array(found)
        if list != events { events = list }
    }

    func next(after now: Date) -> CalendarEventInfo? {
        events.first { $0.end > now }
    }

    func upcoming(after now: Date, limit: Int) -> [CalendarEventInfo] {
        Array(events.filter { $0.end > now }.prefix(limit))
    }
}
