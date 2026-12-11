import AppKit

@MainActor
final class FocusTimerService: ObservableObject {
    static let shared = FocusTimerService()

    @Published private(set) var duration: TimeInterval = 25 * 60
    @Published private(set) var endDate: Date?
    @Published private(set) var pausedRemaining: TimeInterval?
    @Published private(set) var justFinished = false

    private var finishTimer: Timer?

    private init() {}

    var isRunning: Bool { endDate != nil }
    var isPaused: Bool { pausedRemaining != nil }
    var isIdle: Bool { !isRunning && !isPaused }

    func remaining(at now: Date) -> TimeInterval {
        if let endDate { return max(0, endDate.timeIntervalSince(now)) }
        if let pausedRemaining { return pausedRemaining }
        return duration
    }

    func progress(at now: Date) -> Double {
        duration > 0 ? 1 - remaining(at: now) / duration : 0
    }

    func toggle() {
        if isRunning { pause() } else { start() }
    }

    func start() {
        let remaining = pausedRemaining ?? duration
        pausedRemaining = nil
        justFinished = false
        endDate = Date().addingTimeInterval(remaining)
        finishTimer?.invalidate()
        finishTimer = Timer.scheduledTimer(withTimeInterval: remaining, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
    }

    func pause() {
        guard let end = endDate else { return }
        pausedRemaining = max(0, end.timeIntervalSinceNow)
        endDate = nil
        finishTimer?.invalidate()
    }

    func reset() {
        finishTimer?.invalidate()
        endDate = nil
        pausedRemaining = nil
        justFinished = false
    }

    func setMinutes(_ minutes: Int) {
        duration = TimeInterval(max(1, minutes) * 60)
        if !isRunning { pausedRemaining = nil }
    }

    private func finish() {
        endDate = nil
        pausedRemaining = nil
        justFinished = true
        Haptics.play(TactModel.shared.config.general.hapticTimer)
        NSSound(named: "Glass")?.play()
    }
}
