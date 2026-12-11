import Foundation
import IOKit.ps

@MainActor
final class BatteryService: ObservableObject {
    static let shared = BatteryService()

    @Published private(set) var hasBattery = false
    @Published private(set) var level: Double = 1
    @Published private(set) var isCharging = false
    @Published private(set) var onAC = true
    @Published private(set) var minutesRemaining: Int?
    @Published private(set) var thermal: ProcessInfo.ThermalState = .nominal

    private var timer: Timer?

    private init() {}

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        thermal = ProcessInfo.processInfo.thermalState
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            hasBattery = false
            return
        }
        var sources: [CFTypeRef] = []
        if let array = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() {
            sources = (array as NSArray).map { $0 as CFTypeRef }
        }
        var found = false
        for source in sources {
            guard let unmanaged = IOPSGetPowerSourceDescription(info, source) else { continue }
            let description = unmanaged.takeUnretainedValue() as NSDictionary
            guard let desc = description as? [String: Any],
                  (desc["Type"] as? String) == "InternalBattery" else { continue }
            found = true
            let current = desc["Current Capacity"] as? Int ?? 0
            let maxCapacity = desc["Max Capacity"] as? Int ?? 100
            level = maxCapacity > 0 ? min(1, Double(current) / Double(maxCapacity)) : 0
            isCharging = desc["Is Charging"] as? Bool ?? false
            onAC = (desc["Power Source State"] as? String) == "AC Power"
            let key = isCharging ? "Time to Full Charge" : "Time to Empty"
            if let minutes = desc[key] as? Int, minutes > 0 {
                minutesRemaining = minutes
            } else {
                minutesRemaining = nil
            }
        }
        hasBattery = found
        if !found {
            onAC = true
            isCharging = false
            minutesRemaining = nil
        }
    }

    var thermalTitle: String {
        switch thermal {
        case .nominal: return "Normal"
        case .fair: return "Warm"
        case .serious: return "Hot"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    var symbol: String {
        if !hasBattery { return "powerplug" }
        if isCharging { return "battery.100.bolt" }
        switch level {
        case ..<0.13: return "battery.0"
        case ..<0.38: return "battery.25"
        case ..<0.63: return "battery.50"
        case ..<0.88: return "battery.75"
        default: return "battery.100"
        }
    }

    var statusText: String {
        if !hasBattery { return "Power adapter" }
        if isCharging { return "Charging" }
        if onAC { return "Plugged in" }
        return "On battery"
    }

    var remainingText: String? {
        guard let minutes = minutesRemaining else { return nil }
        let h = minutes / 60
        let m = minutes % 60
        let time = h > 0 ? "\(h) h \(m) min" : "\(m) min"
        return isCharging ? "\(time) until full" : "\(time) left"
    }
}
