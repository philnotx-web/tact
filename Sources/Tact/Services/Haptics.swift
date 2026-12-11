import AppKit

/// Trackpad feedback. You feel it while a finger rests on a Force Touch trackpad.
@MainActor
enum Haptics {
    static func play(_ kind: HapticKind, force: Bool = false) {
        guard force || TactModel.shared.config.general.hapticsEnabled else { return }
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        switch kind {
        case .off: return
        case .generic: pattern = .generic
        case .alignment: pattern = .alignment
        case .levelChange: pattern = .levelChange
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}
