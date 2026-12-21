import Foundation

/// How a 3D icon in the Dock moves: under the pointer, or while its app starts.
enum IconMotion: String, Codable, CaseIterable, Identifiable {
    case sway, tilt, spin, flip, hop, wobble, off
    var id: String { rawValue }

    /// Starting has no pointer to lean towards.
    static let forLaunch: [IconMotion] = [.spin, .flip, .hop, .wobble, .sway, .off]

    var title: String {
        switch self {
        case .sway: return "Sway"
        case .tilt: return "Follow"
        case .spin: return "Spin"
        case .flip: return "Flip"
        case .hop: return "Hop"
        case .wobble: return "Wobble"
        case .off: return "Off"
        }
    }

    var symbol: String {
        switch self {
        case .sway: return "arrow.left.and.right"
        case .tilt: return "cursorarrow.motionlines"
        case .spin: return "arrow.triangle.2.circlepath"
        case .flip: return "arrow.up.arrow.down"
        case .hop: return "arrow.up"
        case .wobble: return "water.waves"
        case .off: return "nosign"
        }
    }

    var seconds: Double {
        switch self {
        case .sway: return 0.75
        case .tilt: return 1.5
        case .spin, .flip: return 0.95
        case .hop: return 0.8
        case .wobble: return 0.9
        case .off: return 0
        }
    }

    /// Where the body is at `t` (0…1). Every motion starts and ends at rest.
    func pose(_ t: Double) -> IconPose {
        guard t > 0, t < 1 else { return IconPose() }
        let ease = t * t * (3 - 2 * t), arc = sin(t * .pi)
        var pose = IconPose()
        switch self {
        case .sway:
            // Turns away, comes back past the middle and settles.
            pose.yaw = sin(t * 2 * .pi) * exp(-t * 2.6) * 0.85
            pose.pitch = arc * -0.14
        case .tilt:
            // Shown in the Studio without a pointer: looks around once.
            pose.yaw = sin(t * 2 * .pi) * 0.5
            pose.pitch = sin(t * 4 * .pi) * 0.22
        case .spin:
            pose.yaw = ease * 2 * .pi
            pose.pitch = arc * 0.12
        case .flip:
            pose.pitch = ease * -2 * .pi
            pose.lift = arc * 0.08
        case .hop:
            // One high hop, one low, with a give on each landing.
            if t < 0.56 {
                let k = t / 0.56
                pose.lift = 4 * k * (1 - k) * 0.22
                pose.pitch = sin(k * 2 * .pi) * -0.22
            } else if t < 0.84 {
                let k = (t - 0.56) / 0.28
                pose.lift = 4 * k * (1 - k) * 0.06
            }
            func landing(_ at: Double, _ width: Double) -> Double { exp(-pow((t - at) / width, 2)) }
            pose.squash = (landing(0.56, 0.05) * 0.14 + landing(0.84, 0.04) * 0.05) * min(1, (1 - t) / 0.08)
        case .wobble:
            // Like jelly that was poked.
            let fade = exp(-t * 3.4) * (1 - t)
            pose.squash = sin(t * 6 * .pi) * fade * 0.20
            pose.roll = sin(t * 5 * .pi) * fade * 0.16
        case .off:
            break
        }
        return pose
    }
}

struct IconPose: Equatable {
    /// Turns, in radians.
    var yaw = 0.0, pitch = 0.0, roll = 0.0
    /// Up from the bar, as a share of the icon's size.
    var lift = 0.0
    /// Pressed flat (positive) or stretched, standing on the bar.
    var squash = 0.0
}
