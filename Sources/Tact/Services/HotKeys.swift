import AppKit
import Carbon.HIToolbox

enum HotKeyAction: String, CaseIterable, Identifiable {
    case toggleVisibility, openEditor, nextScene, playPause
    /// Window placement, like BetterSnapTool, but above the Tact Dock in one step.
    case snapFull, snapLeft, snapRight
    case snapTopLeft, snapBottomLeft, snapTopRight, snapBottomRight

    var isSnap: Bool { placement != nil }

    var placement: WindowGuard.Placement? {
        switch self {
        case .snapFull: return .full
        case .snapLeft: return .left
        case .snapRight: return .right
        case .snapTopLeft: return .topLeft
        case .snapBottomLeft: return .bottomLeft
        case .snapTopRight: return .topRight
        case .snapBottomRight: return .bottomRight
        default: return nil
        }
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .toggleVisibility: return "Show or hide all Tact surfaces"
        case .openEditor: return "Open the Tact window"
        case .nextScene: return "Switch to the next scene"
        case .playPause: return "Play or pause"
        case .snapFull: return "Fill the screen above the Dock"
        case .snapLeft: return "Left half of the screen"
        case .snapRight: return "Right half of the screen"
        case .snapTopLeft: return "Top left quarter"
        case .snapBottomLeft: return "Bottom left quarter"
        case .snapTopRight: return "Top right quarter"
        case .snapBottomRight: return "Bottom right quarter"
        }
    }

    var symbol: String {
        switch self {
        case .toggleVisibility: return "eye"
        case .openEditor: return "macwindow"
        case .nextScene: return "square.stack.3d.up"
        case .playPause: return "playpause"
        case .snapFull: return "rectangle.inset.filled"
        case .snapLeft: return "rectangle.lefthalf.inset.filled"
        case .snapRight: return "rectangle.righthalf.inset.filled"
        case .snapTopLeft: return "rectangle.inset.topleft.filled"
        case .snapBottomLeft: return "rectangle.inset.bottomleft.filled"
        case .snapTopRight: return "rectangle.inset.topright.filled"
        case .snapBottomRight: return "rectangle.inset.bottomright.filled"
        }
    }

    var keyCode: UInt32 {
        switch self {
        case .toggleVisibility: return UInt32(kVK_ANSI_T)
        case .openEditor: return UInt32(kVK_ANSI_E)
        case .nextScene: return UInt32(kVK_ANSI_S)
        case .playPause: return UInt32(kVK_Space)
        case .snapFull: return UInt32(kVK_ANSI_0)
        case .snapLeft: return UInt32(kVK_ANSI_1)
        case .snapRight: return UInt32(kVK_ANSI_2)
        case .snapTopLeft: return UInt32(kVK_ANSI_5)
        case .snapBottomLeft: return UInt32(kVK_ANSI_6)
        case .snapTopRight: return UInt32(kVK_ANSI_7)
        case .snapBottomRight: return UInt32(kVK_ANSI_8)
        }
    }

    var keyName: String {
        switch self {
        case .toggleVisibility: return "T"
        case .openEditor: return "E"
        case .nextScene: return "S"
        case .playPause: return "Space"
        case .snapFull: return "0"
        case .snapLeft: return "1"
        case .snapRight: return "2"
        case .snapTopLeft: return "5"
        case .snapBottomLeft: return "6"
        case .snapTopRight: return "7"
        case .snapBottomRight: return "8"
        }
    }

    var modifiers: UInt32 { isSnap ? UInt32(cmdKey) : UInt32(controlKey | optionKey | cmdKey) }

    var display: String { (isSnap ? "⌘" : "⌃⌥⌘ ") + keyName }

    var numericID: UInt32 {
        UInt32((HotKeyAction.allCases.firstIndex(of: self) ?? 0) + 1)
    }
}

/// Global shortcuts via Carbon's RegisterEventHotKey (no Accessibility permission needed).
@MainActor
final class HotKeyCenter: ObservableObject {
    static let shared = HotKeyCenter()

    var onAction: ((HotKeyAction) -> Void)?

    private var refs: [HotKeyAction: EventHotKeyRef] = [:]
    private var handlerInstalled = false
    /// Shortcuts another app (BetterSnapTool …) already holds.
    @Published private(set) var taken: Set<HotKeyAction> = []
    /// Other helpers that also move windows on ⌘0–8 or when dragged to an edge,
    /// so windows would move twice.
    @Published private(set) var snapConflicts: [String] = []
    private var loggedOnce = false

    private init() {}

    func apply(disabled: Set<String>) {
        for (_, ref) in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
        installHandlerIfNeeded()
        var taken: Set<HotKeyAction> = []
        for action in HotKeyAction.allCases where !disabled.contains(action.rawValue) {
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: OSType(0x5441_4354), id: action.numericID) // 'TACT'
            let status = RegisterEventHotKey(action.keyCode, action.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
            if status == OSStatus(noErr), let ref {
                refs[action] = ref
            } else {
                taken.insert(action)
            }
        }
        if taken != self.taken || !loggedOnce {
            loggedOnce = true
            self.taken = taken
            let names = taken.map(\.display).sorted().joined(separator: " ")
            windowLog.notice("shortcuts held by another app: \(names.isEmpty ? "none" : names, privacy: .public)")
        }
    }

    /// Window helpers listen to their shortcuts even when Tact holds them, so both
    /// would move the window. Looks at BetterSnapTool, Divvy, Cinch and macOS tiling.
    func checkSnapConflicts() {
        var found: [String] = []
        let snapCodes: Set<Int> = [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8]
        func running(_ id: String) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty }
        func value(_ key: String, _ id: String) -> Any? {
            CFPreferencesAppSynchronize(id as CFString)
            return CFPreferencesCopyAppValue(key as CFString, id as CFString)
        }

        if running("com.hegenberg.BetterSnapTool") {
            let keys = (value("registeredHotkeys", "com.hegenberg.BetterSnapTool") as? [String: Any]) ?? [:]
            let uses = keys.values.contains { entry in
                guard let dict = entry as? [String: Any],
                      let code = (dict["keyCode"] as? NSNumber)?.intValue,
                      let mods = (dict["modifiers"] as? NSNumber)?.intValue else { return false }
                return snapCodes.contains(code) && mods == cmdKey
            }
            if uses { found.append("BetterSnapTool") }
        }
        if running("com.mizage.Divvy"),
           let data = value("shortcuts", "com.mizage.Divvy") as? Data,
           let archive = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let objects = archive["$objects"] as? [Any] {
            let uses = objects.contains { item in
                guard let dict = item as? [String: Any],
                      let code = (dict["keyComboCode"] as? NSNumber)?.intValue,
                      let flags = (dict["keyComboFlags"] as? NSNumber)?.intValue else { return false }
                let enabled = (dict["enabled"] as? NSNumber)?.boolValue ?? true
                return enabled && snapCodes.contains(code) && flags & 0xFFFF0000 == Int(NSEvent.ModifierFlags.command.rawValue)
            }
            if uses { found.append("Divvy") }
        }
        if running("com.irradiatedsoftware.Cinch") { found.append("Cinch") }
        let tiling = (value("EnableTilingByEdgeDrag", "com.apple.WindowManager") as? NSNumber)?.boolValue ?? true
        if tiling, ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0)) {
            found.append("macOS tiling")
        }

        if found != snapConflicts {
            snapConflicts = found
            windowLog.notice("snap conflicts: \(found.isEmpty ? "none" : found.joined(separator: ", "), privacy: .public)")
        }
    }

    fileprivate func fire(_ rawID: UInt32) {
        guard let action = HotKeyAction.allCases.first(where: { $0.numericID == rawID }) else { return }
        onAction?(action)
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        _ = InstallEventHandler(GetApplicationEventTarget(), { (_, event, _) -> OSStatus in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            if status == OSStatus(noErr) {
                let raw = hotKeyID.id
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { HotKeyCenter.shared.fire(raw) }
                }
            }
            return OSStatus(noErr)
        }, 1, &spec, nil, nil)
    }
}
