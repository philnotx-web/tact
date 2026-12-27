import AppKit
import AudioToolbox
import CoreAudio
import os

private let appVolumeLog = Logger(subsystem: "app.tact", category: "app-volume")

/// An app that plays sound, with all its helper processes (a browser's tabs play
/// from helpers, Safari's from WebKit).
struct AudioApp: Identifiable, Equatable {
    let id: String
    let name: String
    let pid: pid_t
    var playing: Bool
}

/// A volume for each app, done the native way (macOS 14.2+): Tact taps the app's
/// sound, which mutes it at the source, and plays it again on the same output at
/// the level you chose. An app at 100% is left alone entirely. Needs "System Audio
/// Recording"; nothing is recorded or stored.
@MainActor
final class AppVolumeService: ObservableObject {
    static let shared = AppVolumeService()

    enum Access { case granted, denied, unknown, unsupported }

    /// Apps playing sound now or a moment ago, and apps with a level of their own.
    @Published private(set) var apps: [AudioApp] = []
    /// Every app that uses sound (playing or not), for choosing what a volume
    /// widget controls. Music and Spotify are in it whenever they run.
    @Published private(set) var audioApps: [AudioApp] = []
    /// 0…1 by bundle id. Apps not listed play at full volume.
    @Published private(set) var levels: [String: Double]
    /// The own volume of apps that have one (Music, Spotify), as they report it.
    @Published private(set) var scriptLevels: [String: Double] = [:]
    @Published private(set) var access: Access = .unknown

    /// Apps with a volume of their own that Tact sets by asking them: no tap and
    /// no audio permission, just the Automation access Now Playing uses anyway.
    static let scriptable: Set<String> = ["com.apple.Music", "com.spotify.client"]
    /// Players answer when they have time. They are asked away from the main thread, one
    /// question at a time, so a slow one never holds up the Dock.
    private let scriptQueue = DispatchQueue(label: "app.tact.player-volume", qos: .userInitiated)
    private lazy var scriptSender = PlayerVolumeSender(queue: scriptQueue)
    private var scriptReading = false
    /// Counts what you set, so an older answer does not move the slider back.
    private var scriptChanges = 0
    private var ticks = 0

    private var processes: [String: [AudioObjectID]] = [:]
    private var lastHeard: [String: Date] = [:]
    private var mutedFrom: [String: Double] = [:]
    private var taps: [String: AnyObject] = [:]
    private var viewers = 0
    /// How many of them show the volume of Music or Spotify.
    private var playerViewers = 0
    private var timer: Timer?
    private var listening = false
    private var listBlock: AudioObjectPropertyListenerBlock?
    private var deviceBlock: AudioObjectPropertyListenerBlock?

    private static let levelsKey = "appVolume.levels"

    private init() {
        levels = (UserDefaults.standard.dictionary(forKey: Self.levelsKey) as? [String: Double]) ?? [:]
        access = Self.checkAccess()
    }

    /// At launch: brings back the levels you set.
    func start() {
        appVolumeLog.info("access at launch: \(String(describing: self.access), privacy: .public)")
        guard access != .unsupported else { return }
        updateListening()
        refresh()
    }

    /// Fresh lists right now, for a menu that is about to open.
    func refreshNow() {
        refresh()
        readScriptLevels()
    }

    /// While a volume widget shows the apps, the list follows what plays.
    func addViewer() {
        viewers += 1
        guard viewers == 1, access != .unsupported else { return }
        access = Self.checkAccess()
        updateListening()
        refresh()
        readScriptLevels()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshSoon()
                // Music and Spotify are asked less often, and only while their volume is
                // on show: each question is an Apple Event.
                self.ticks += 1
                if self.ticks % 2 == 0, self.playerViewers > 0 { self.readScriptLevels() }
            }
        }
    }

    func removeViewer() {
        viewers = max(0, viewers - 1)
        guard viewers == 0 else { return }
        timer?.invalidate()
        timer = nil
        updateListening()
    }

    /// For a widget that shows the volume of Music or Spotify, on top of `addViewer`.
    func addPlayerViewer() {
        playerViewers += 1
        if access != .unsupported { readScriptLevels() }
    }

    func removePlayerViewer() { playerViewers = max(0, playerViewers - 1) }

    var isSupported: Bool { access != .unsupported }

    func level(for id: String) -> Double {
        if Self.scriptable.contains(id) { return scriptLevels[id] ?? 1 }
        return levels[id] ?? 1
    }

    func isRunning(_ id: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    func set(_ value: Double, for id: String) {
        let clamped = min(max(value, 0), 1)
        if clamped > 0 { mutedFrom[id] = nil }
        if Self.scriptable.contains(id) {
            scriptLevels[id] = clamped
            scriptChanges += 1
            if isRunning(id) { scriptSender.send(Int((clamped * 100).rounded()), to: id) }
            return
        }
        levels[id] = clamped > 0.995 ? nil : clamped
        UserDefaults.standard.set(levels, forKey: Self.levelsKey)
        whenAllowed { [weak self] in
            self?.updateListening()
            self?.syncTaps()
        }
    }

    func toggleMute(_ id: String) {
        let current = level(for: id)
        if current > 0 {
            mutedFrom[id] = current
            set(0, for: id)
        } else {
            set(mutedFrom[id] ?? 1, for: id)
        }
    }

    /// Back to full volume for every app.
    func resetAll() {
        levels = [:]
        UserDefaults.standard.set(levels, forKey: Self.levelsKey)
        syncTaps()
        updateListening()
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Apps with their own volume

    /// Asks the running apps that have their own volume what it is.
    private func readScriptLevels() {
        guard !scriptReading else { return }
        let ids = Self.scriptable.filter { isRunning($0) }
        guard !ids.isEmpty else { return }
        scriptReading = true
        let changes = scriptChanges
        scriptQueue.async {
            let answers = ids.compactMap { id in PlayerVolume.of(id).map { (id, Double($0) / 100) } }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.scriptReading = false
                    guard changes == self.scriptChanges else { return }
                    for (id, level) in answers where self.scriptLevels[id] != level { self.scriptLevels[id] = level }
                }
            }
        }
    }

    // MARK: Permission

    private static let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)

    private static func checkAccess() -> Access {
        guard #available(macOS 14.2, *) else { return .unsupported }
        guard let tcc, let symbol = dlsym(tcc, "TCCAccessPreflight") else { return .unknown }
        typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int
        switch unsafeBitCast(symbol, to: Preflight.self)("kTCCServiceAudioCapture" as CFString, nil) {
        case 0: return .granted
        case 1: return .denied
        default: return .unknown
        }
    }

    /// Runs `action` once Tact may hear the apps; asks macOS the first time.
    /// Without an answer no app is tapped, so nothing goes quiet by mistake.
    private func whenAllowed(_ action: @escaping @MainActor () -> Void) {
        access = Self.checkAccess()
        switch access {
        case .granted:
            action()
        case .denied, .unsupported:
            break
        case .unknown:
            guard let tcc = Self.tcc, let symbol = dlsym(tcc, "TCCAccessRequest") else {
                // No way to ask ahead: tapping makes macOS ask by itself.
                action()
                return
            }
            typealias Request = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void
            unsafeBitCast(symbol, to: Request.self)("kTCCServiceAudioCapture" as CFString, nil) { granted in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.access = granted ? .granted : .denied
                        if granted { action() }
                    }
                }
            }
        }
    }

    // MARK: Following the apps

    private typealias Found = [String: (name: String, pid: pid_t, playing: Bool, objects: [AudioObjectID])]
    private let lookQueue = DispatchQueue(label: "app.tact.audio-apps", qos: .utility)
    private var looking = false

    private func refresh() {
        guard #available(macOS 14.2, *) else { return }
        take(Self.look())
    }

    /// The regular look around: some fifteen milliseconds of questions, so not on the
    /// main thread, where they would drop frames once a second.
    private func refreshSoon() {
        guard #available(macOS 14.2, *), !looking else { return }
        looking = true
        lookQueue.async {
            let found = Self.look()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.looking = false
                    self.take(found)
                }
            }
        }
    }

    /// Whose sound an audio process is. Asking macOS takes far longer than asking whether it
    /// plays, and the answer stays the same for as long as the process lives.
    private struct Owner {
        let pid: pid_t
        /// Nil: not an app with windows. It can still become one, so that is asked again.
        let app: (id: String, name: String, pid: pid_t)?
        let asked: Date
    }
    nonisolated private static let ownersLock = NSLock()
    nonisolated(unsafe) private static var owners: [AudioObjectID: Owner] = [:]

    @available(macOS 14.2, *)
    nonisolated private static func owner(of object: AudioObjectID, pid: pid_t, now: Date) -> Owner {
        if let known = ownersLock.withLock({ owners[object] }), known.pid == pid,
           known.app != nil || now.timeIntervalSince(known.asked) < 5 { return known }
        let responsible = Self.responsiblePID(for: pid)
        var found: (String, String, pid_t)?
        if let app = NSRunningApplication(processIdentifier: responsible) ?? NSRunningApplication(processIdentifier: pid),
           app.activationPolicy == .regular, let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier {
            found = (id, app.localizedName ?? id, app.processIdentifier)
        }
        let made = Owner(pid: pid, app: found, asked: now)
        ownersLock.withLock { owners[object] = made }
        return made
    }

    @available(macOS 14.2, *)
    nonisolated private static func look() -> Found {
        var found: Found = [:]
        let now = Date()
        let objects = Self.processObjects()
        ownersLock.withLock {
            guard owners.count > objects.count else { return }
            let living = Set(objects)
            owners = owners.filter { living.contains($0.key) }
        }
        for object in objects {
            let pid = Self.pid(of: object)
            guard pid > 0, pid != getpid() else { continue }
            guard let app = Self.owner(of: object, pid: pid, now: now).app else { continue }
            let id = app.id
            var entry = found[id] ?? (app.name, app.pid, false, [])
            entry.objects.append(object)
            if Self.isPlaying(object) { entry.playing = true }
            found[id] = entry
        }
        return found
    }

    private func take(_ found: Found) {
        // The recordings never show what really plays on this Mac.
        let found = DemoStage.isOn ? found.filter { $0.key == "com.apple.Music" } : found
        let now = Date()
        for (id, entry) in found where entry.playing { lastHeard[id] = now }
        let list = found.compactMap { id, entry -> AudioApp? in
            let recent = lastHeard[id].map { now.timeIntervalSince($0) < 30 } ?? false
            guard entry.playing || recent || levels[id] != nil else { return nil }
            return AudioApp(id: id, name: entry.name, pid: entry.pid, playing: entry.playing)
        }
        .sorted { ($0.playing ? 0 : 1, $0.name) < ($1.playing ? 0 : 1, $1.name) }
        if list != apps { apps = list }

        var all = found.map { id, entry in AudioApp(id: id, name: entry.name, pid: entry.pid, playing: entry.playing) }
        for id in Self.scriptable where found[id] == nil {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
                all.append(AudioApp(id: id, name: app.localizedName ?? id, pid: app.processIdentifier, playing: false))
            }
        }
        all.sort { ($0.playing ? 0 : 1, $0.name) < ($1.playing ? 0 : 1, $1.name) }
        if all != audioApps { audioApps = all }

        let objects = found.mapValues { $0.objects.sorted() }
        if objects != processes {
            processes = objects
            syncTaps()
        }
    }

    /// One tap for each app that plays at a level of its own; none for the rest.
    private func syncTaps() {
        guard #available(macOS 14.2, *) else { return }
        let output = Self.defaultOutputUID()
        let allowed = access == .granted || (access == .unknown && Self.tcc.flatMap { dlsym($0, "TCCAccessRequest") } == nil)
        for (id, object) in taps {
            guard let tap = object as? AppVolumeTap else { continue }
            let level = levels[id]
            if !allowed || level == nil || processes[id] != tap.objects || output != tap.outputUID {
                tap.stop()
                taps[id] = nil
            } else if let level {
                tap.setLevel(level)
            }
        }
        guard allowed, let output else { return }
        for (id, level) in levels where taps[id] == nil && !Self.scriptable.contains(id) {
            guard let objects = processes[id], !objects.isEmpty else { continue }
            let tap = AppVolumeTap(objects: objects, outputUID: output, level: level)
            if tap.start() {
                taps[id] = tap
            } else {
                appVolumeLog.notice("could not tap \(id, privacy: .public)")
            }
        }
    }

    /// Listens for apps starting or stopping sound and for a new output while it
    /// matters: some app has a level of its own, or a widget shows the list.
    private func updateListening() {
        guard #available(macOS 14.2, *) else { return }
        let wanted = !levels.isEmpty || viewers > 0
        guard wanted != listening else { return }
        listening = wanted
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = Self.globalAddress(kAudioHardwarePropertyProcessObjectList)
        var device = Self.globalAddress(kAudioHardwarePropertyDefaultOutputDevice)
        if wanted {
            let onList: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh() } }
            }
            let onDevice: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.syncTaps() } }
            }
            listBlock = onList
            deviceBlock = onDevice
            AudioObjectAddPropertyListenerBlock(system, &list, .main, onList)
            AudioObjectAddPropertyListenerBlock(system, &device, .main, onDevice)
        } else {
            if let listBlock { AudioObjectRemovePropertyListenerBlock(system, &list, .main, listBlock) }
            if let deviceBlock { AudioObjectRemovePropertyListenerBlock(system, &device, .main, deviceBlock) }
            listBlock = nil
            deviceBlock = nil
        }
    }

    // MARK: Core Audio helpers

    nonisolated private static func globalAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    @available(macOS 14.2, *)
    nonisolated private static func processObjects() -> [AudioObjectID] {
        var address = globalAddress(kAudioHardwarePropertyProcessObjectList)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    @available(macOS 14.2, *)
    nonisolated private static func pid(of object: AudioObjectID) -> pid_t {
        var address = globalAddress(kAudioProcessPropertyPID)
        var pid: pid_t = -1
        var size = UInt32(MemoryLayout<pid_t>.size)
        AudioObjectGetPropertyData(object, &address, 0, nil, &size, &pid)
        return pid
    }

    @available(macOS 14.2, *)
    nonisolated private static func isPlaying(_ object: AudioObjectID) -> Bool {
        var address = globalAddress(kAudioProcessPropertyIsRunningOutput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
        return value != 0
    }

    /// The app a helper process works for (Chrome's helpers, Safari's WebKit).
    nonisolated private static let responsibility: (@convention(c) (pid_t) -> pid_t)? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: (@convention(c) (pid_t) -> pid_t).self)
    }()

    nonisolated private static func responsiblePID(for pid: pid_t) -> pid_t {
        let owner = responsibility?(pid) ?? pid
        return owner > 0 ? owner : pid
    }

    static func defaultOutputUID() -> String? {
        var address = globalAddress(kAudioHardwarePropertyDefaultOutputDevice)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown else { return nil }
        address.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr, let uid else { return nil }
        return uid.takeRetainedValue() as String
    }
}

/// The own volume of Music and Spotify, 0…100, asked for and set with plain Apple Events.
/// (AppleScript only works on the main thread, and waits there for the answer.)
private enum PlayerVolume {
    private static func code(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }

    private static func event(_ verb: String, to id: String) -> NSAppleEventDescriptor? {
        let property = NSAppleEventDescriptor.record()
        property.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: code("want"))
        property.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: code("form"))
        property.setDescriptor(NSAppleEventDescriptor(typeCode: code("pVol")), forKeyword: code("seld"))
        property.setDescriptor(NSAppleEventDescriptor.null(), forKeyword: code("from"))
        guard let volume = property.coerce(toDescriptorType: code("obj ")) else { return nil }
        let event = NSAppleEventDescriptor(eventClass: code("core"), eventID: code(verb),
                                           targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: id),
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(volume, forKeyword: code("----"))
        return event
    }

    static func of(_ id: String) -> Int? {
        guard let reply = try? event("getd", to: id)?.sendEvent(options: .waitForReply, timeout: 3),
              let value = reply.paramDescriptor(forKeyword: code("----")), value.descriptorType != code("null") else { return nil }
        return Int(value.int32Value)
    }

    static func set(_ percent: Int, of id: String) {
        guard let event = event("setd", to: id) else { return }
        event.setParam(NSAppleEventDescriptor(int32: Int32(percent)), forKeyword: code("data"))
        _ = try? event.sendEvent(options: .waitForReply, timeout: 3)
    }
}

/// Passes levels on to the players while you drag: always the newest one, up to sixty a
/// second. Nothing here waits for the main thread. Its timers stand still for as long as
/// the mouse button is down, so with one of those you would hear nothing until you let go.
private final class PlayerVolumeSender: @unchecked Sendable {
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var newest: [String: Int] = [:]
    private var sending = false

    init(queue: DispatchQueue) { self.queue = queue }

    func send(_ percent: Int, to id: String) {
        let idle = lock.withLock {
            newest[id] = percent
            defer { sending = true }
            return !sending
        }
        if idle { queue.async { self.drain() } }
    }

    private func drain() {
        var sent: [String: Int] = [:]
        while let levels = takeNewest() {
            for (id, percent) in levels where sent[id] != percent {
                PlayerVolume.set(percent, of: id)
                sent[id] = percent
            }
            usleep(16_000)
        }
    }

    private func takeNewest() -> [String: Int]? {
        lock.withLock {
            guard !newest.isEmpty else {
                sending = false
                return nil
            }
            defer { newest = [:] }
            return newest
        }
    }
}

/// The sound of one app: tapped (which silences it at the source), scaled, and
/// played on the output it was meant for.
@available(macOS 14.2, *)
final class AppVolumeTap: @unchecked Sendable {
    let objects: [AudioObjectID]
    let outputUID: String

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "app.tact.app-volume", qos: .userInteractive)
    /// Written on the main thread, read on the audio thread (one aligned float).
    private let target = UnsafeMutablePointer<Float>.allocate(capacity: 1)
    /// Audio thread only: where the last block ended, so changes ramp without clicks.
    private var current: Float

    init(objects: [AudioObjectID], outputUID: String, level: Double) {
        self.objects = objects
        self.outputUID = outputUID
        let gain = Self.gain(for: level)
        target.initialize(to: gain)
        current = gain
    }

    deinit {
        stop()
        target.deallocate()
    }

    /// Levels feel even: halfway sounds about half as loud.
    private static func gain(for level: Double) -> Float {
        let clamped = Float(min(max(level, 0), 1))
        return clamped * clamped
    }

    func setLevel(_ level: Double) {
        target.pointee = Self.gain(for: level)
    }

    func start() -> Bool {
        let description = CATapDescription(stereoMixdownOfProcesses: objects)
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        description.name = "Tact App Volume"
        guard AudioHardwareCreateProcessTap(description, &tapID) == noErr else { return false }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Tact App Volume",
            kAudioAggregateDeviceUIDKey: "app.tact.app-volume.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString
            ]]
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID) == noErr else { stop(); return false }

        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { [weak self] _, input, _, output, _ in
            self?.render(input, into: output)
        }
        guard status == noErr, let procID, AudioDeviceStart(aggregateID, procID) == noErr else { stop(); return false }
        return true
    }

    func stop() {
        if let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Audio thread

    private func render(_ input: UnsafePointer<AudioBufferList>, into output: UnsafeMutablePointer<AudioBufferList>) {
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        let goal = target.pointee
        let start = current

        // The tap comes last, after any inputs of the output device itself.
        let source = inputs.count > 0 ? inputs[inputs.count - 1] : AudioBuffer()
        let sourceData = source.mData?.assumingMemoryBound(to: Float.self)
        let sourceChannels = max(Int(source.mNumberChannels), 1)
        let sourceFrames = Int(source.mDataByteSize) / MemoryLayout<Float>.size / sourceChannels
        let totalChannels = outputs.reduce(0) { $0 + Int($1.mNumberChannels) }

        var base = 0
        for buffer in outputs {
            guard let raw = buffer.mData else { continue }
            let data = raw.assumingMemoryBound(to: Float.self)
            let channels = max(Int(buffer.mNumberChannels), 1)
            let frames = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / channels
            let step = frames > 1 ? (goal - start) / Float(frames - 1) : 0
            for frame in 0..<frames {
                let gain = frames > 1 ? start + step * Float(frame) : goal
                for c in 0..<channels {
                    let channel = base + c
                    var sample: Float = 0
                    if let sourceData, frame < sourceFrames {
                        if totalChannels == 1 {
                            // A mono output gets both sides.
                            var sum: Float = 0
                            for s in 0..<sourceChannels { sum += sourceData[frame * sourceChannels + s] }
                            sample = sum / Float(sourceChannels)
                        } else if channel < sourceChannels {
                            sample = sourceData[frame * sourceChannels + channel]
                        }
                    }
                    data[frame * channels + c] = sample * gain
                }
            }
            base += channels
        }
        current = goal
    }
}
