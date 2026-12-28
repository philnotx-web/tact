import AppKit
import Darwin

// MARK: - Weather

/// Weather from Open-Meteo (free, no account). You pick the city; Tact never asks
/// for your location.
@MainActor
final class WeatherService: ObservableObject {
    static let shared = WeatherService()

    struct Day: Equatable, Identifiable {
        var id: Date { date }
        var date: Date
        var high: Double
        var low: Double
        var code: Int
    }

    struct Report: Equatable {
        var place: String
        var temperature: Double
        var code: Int
        var isDay: Bool
        var days: [Day]
    }

    @Published private(set) var report: Report?
    @Published private(set) var failed = false
    @Published private(set) var city = ""

    private var timer: Timer?
    private var task: Task<Void, Never>?

    private init() {}

    /// Called when the widgets change. Polls every 15 minutes while a weather widget exists.
    func configure(city: String?) {
        let name = (city ?? "").trimmingCharacters(in: .whitespaces)
        guard let _ = city else {
            timer?.invalidate()
            timer = nil
            return
        }
        if name != self.city {
            self.city = name
            report = nil
            refresh()
        }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    func refresh() {
        guard !city.isEmpty else { return }
        task?.cancel()
        let city = city
        task = Task { [weak self] in
            do {
                var geo = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
                geo.queryItems = [
                    URLQueryItem(name: "name", value: city),
                    URLQueryItem(name: "count", value: "1"),
                    URLQueryItem(name: "language", value: Locale.current.language.languageCode?.identifier ?? "en")
                ]
                let (geoData, _) = try await URLSession.shared.data(from: geo.url!)
                let geoJSON = try JSONSerialization.jsonObject(with: geoData) as? [String: Any]
                guard let place = (geoJSON?["results"] as? [[String: Any]])?.first,
                      let lat = place["latitude"] as? Double, let lon = place["longitude"] as? Double else {
                    self?.failed = true
                    return
                }
                var forecast = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
                forecast.queryItems = [
                    URLQueryItem(name: "latitude", value: String(lat)),
                    URLQueryItem(name: "longitude", value: String(lon)),
                    URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
                    URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,weather_code"),
                    URLQueryItem(name: "timezone", value: "auto"),
                    URLQueryItem(name: "forecast_days", value: "5")
                ]
                let (data, _) = try await URLSession.shared.data(from: forecast.url!)
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let current = json["current"] as? [String: Any],
                      let daily = json["daily"] as? [String: Any] else {
                    self?.failed = true
                    return
                }
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                let dates = (daily["time"] as? [String] ?? []).compactMap(formatter.date(from:))
                let highs = daily["temperature_2m_max"] as? [Double] ?? []
                let lows = daily["temperature_2m_min"] as? [Double] ?? []
                let codes = daily["weather_code"] as? [Int] ?? []
                let days = dates.indices.compactMap { i -> Day? in
                    guard highs.indices.contains(i), lows.indices.contains(i), codes.indices.contains(i) else { return nil }
                    return Day(date: dates[i], high: highs[i], low: lows[i], code: codes[i])
                }
                let report = Report(
                    place: place["name"] as? String ?? city,
                    temperature: (current["temperature_2m"] as? NSNumber)?.doubleValue ?? 0,
                    code: (current["weather_code"] as? NSNumber)?.intValue ?? 0,
                    isDay: ((current["is_day"] as? NSNumber)?.intValue ?? 1) == 1,
                    days: days
                )
                self?.report = report
                self?.failed = false
            } catch {
                if !Task.isCancelled { self?.failed = true }
            }
        }
    }

    /// SF Symbol and words for a WMO weather code.
    static func describe(_ code: Int, day: Bool = true) -> (symbol: String, text: String) {
        switch code {
        case 0: return (day ? "sun.max.fill" : "moon.stars.fill", "Clear")
        case 1, 2: return (day ? "cloud.sun.fill" : "cloud.moon.fill", "Partly cloudy")
        case 3: return ("cloud.fill", "Cloudy")
        case 45, 48: return ("cloud.fog.fill", "Fog")
        case 51, 53, 55, 56, 57: return ("cloud.drizzle.fill", "Drizzle")
        case 61, 63, 65, 66, 67, 80, 81, 82: return ("cloud.rain.fill", "Rain")
        case 71, 73, 75, 77, 85, 86: return ("cloud.snow.fill", "Snow")
        case 95, 96, 99: return ("cloud.bolt.rain.fill", "Thunderstorm")
        default: return ("cloud.fill", "Weather")
        }
    }
}

// MARK: - Clipboard

/// The last texts you copied, kept only in memory while a clipboard widget exists.
/// Passwords and other concealed items (marked by password managers) are skipped.
@MainActor
final class ClipboardService: ObservableObject {
    static let shared = ClipboardService()

    @Published private(set) var items: [String] = []

    private var timer: Timer?
    private var lastCount = NSPasteboard.general.changeCount
    private static let skippedTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
        "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"
    ]

    private init() {}

    func setActive(_ active: Bool) {
        // What you copy never shows on a recording.
        if DemoStage.isOn {
            items = active ? DemoStage.clipboard : []
            return
        }
        if active, timer == nil {
            lastCount = NSPasteboard.general.changeCount
            timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
        } else if !active {
            timer?.invalidate()
            timer = nil
            items = []
        }
    }

    private func poll() {
        let board = NSPasteboard.general
        guard board.changeCount != lastCount else { return }
        lastCount = board.changeCount
        let types = Set((board.types ?? []).map(\.rawValue))
        guard types.isDisjoint(with: Self.skippedTypes),
              let text = board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, text.count < 5000 else { return }
        items.removeAll { $0 == text }
        items.insert(text, at: 0)
        if items.count > 12 { items.removeLast(items.count - 12) }
    }

    /// Puts an earlier item back on the clipboard.
    func copy(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        lastCount = board.changeCount
        items.removeAll { $0 == text }
        items.insert(text, at: 0)
    }

    func clear() { items = [] }
}

// MARK: - System

/// CPU, memory and network use, every two seconds while a system widget exists.
@MainActor
final class SystemStatsService: ObservableObject {
    static let shared = SystemStatsService()

    /// One look at the Mac. Published as a whole: six numbers, one redraw.
    private struct Reading {
        var cpu = 0.0, memory = 0.0, memoryUsedGB = 0.0, download = 0.0, upload = 0.0
        var cpuHistory: [Double] = []
    }
    @Published private var now = Reading()

    var cpu: Double { now.cpu }
    var memory: Double { now.memory }
    var memoryUsedGB: Double { now.memoryUsedGB }
    var download: Double { now.download }
    var upload: Double { now.upload }
    var cpuHistory: [Double] { now.cpuHistory }

    private var timer: Timer?
    private var lastTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var lastNet: (rx: UInt64, tx: UInt64, time: Date)?

    private init() {}

    func setActive(_ active: Bool) {
        if active, timer == nil {
            sample()
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard !PowerState.shared.reduced else { return }
                    self?.sample()
                }
            }
        } else if !active {
            timer?.invalidate()
            timer = nil
        }
    }

    private func sample() {
        var reading = now
        defer { now = reading }
        if DemoStage.isOn {
            let step = Date().timeIntervalSinceReferenceDate / 2
            reading.cpu = 0.14 + 0.05 * sin(step * 0.7) + 0.02 * sin(step * 1.9)
            reading.cpuHistory = Array((reading.cpuHistory + [reading.cpu]).suffix(40))
            (reading.memory, reading.memoryUsedGB) = (0.48, 7.7)
            (reading.download, reading.upload) = (2_400_000, 180_000)
            return
        }
        // CPU
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        if result == KERN_SUCCESS {
            let ticks = (UInt64(info.cpu_ticks.0), UInt64(info.cpu_ticks.1), UInt64(info.cpu_ticks.2), UInt64(info.cpu_ticks.3))
            let seen = (user: ticks.0, system: ticks.1, idle: ticks.2, nice: ticks.3)
            if let last = lastTicks {
                let busy = Double((seen.user - last.user) + (seen.system - last.system) + (seen.nice - last.nice))
                let total = busy + Double(seen.idle - last.idle)
                if total > 0 { reading.cpu = busy / total }
                reading.cpuHistory.append(reading.cpu)
                if reading.cpuHistory.count > 40 { reading.cpuHistory.removeFirst(reading.cpuHistory.count - 40) }
            }
            lastTicks = seen
        }

        // Memory
        var stats = vm_statistics64()
        var vmCount = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let vmResult = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &vmCount)
            }
        }
        if vmResult == KERN_SUCCESS {
            let page = Double(vm_kernel_page_size)
            let used = (Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)) * page
            let total = Double(ProcessInfo.processInfo.physicalMemory)
            reading.memory = total > 0 ? min(used / total, 1) : 0
            reading.memoryUsedGB = used / 1_073_741_824
        }

        // Network
        var rx: UInt64 = 0, tx: UInt64 = 0
        var pointer: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&pointer) == 0, let first = pointer {
            var current: UnsafeMutablePointer<ifaddrs>? = first
            while let interface = current {
                let name = String(cString: interface.pointee.ifa_name)
                if interface.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), !name.hasPrefix("lo"),
                   let data = interface.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                    rx += UInt64(data.pointee.ifi_ibytes)
                    tx += UInt64(data.pointee.ifi_obytes)
                }
                current = interface.pointee.ifa_next
            }
            freeifaddrs(first)
        }
        let time = Date()
        if let last = lastNet, rx >= last.rx, tx >= last.tx {
            let seconds = max(time.timeIntervalSince(last.time), 0.5)
            reading.download = Double(rx - last.rx) / seconds
            reading.upload = Double(tx - last.tx) / seconds
        }
        lastNet = (rx, tx, time)
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond >= 1_000_000 { return String(format: "%.1f MB/s", bytesPerSecond / 1_000_000) }
        if bytesPerSecond >= 1_000 { return String(format: "%.0f KB/s", bytesPerSecond / 1_000) }
        return String(format: "%.0f B/s", bytesPerSecond)
    }
}
