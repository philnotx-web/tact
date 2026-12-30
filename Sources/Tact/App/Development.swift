import Foundation

/// Switches for recording videos and taking pictures (TACT_DEMO, TACT_SNAPSHOT_DIR, …).
///
/// In demo mode, other programs can have Tact move the pointer and click. So the switches
/// only work in a build made for it (`./build.sh --dev`), never in the one people download.
/// The mark is in Info.plist, which the signature covers.
enum Development {
    static let isOn = Bundle.main.object(forInfoDictionaryKey: "TactDevelopment") as? Bool == true

    static func value(_ name: String) -> String? {
        isOn ? ProcessInfo.processInfo.environment[name] : nil
    }
}
