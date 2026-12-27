import AppKit
import Combine

struct NowPlayingInfo: Equatable {
    var title: String
    var artist: String
    var album: String
    var bundleID: String?
    var isPlaying: Bool
    var rate: Double
    var duration: Double
    /// Elapsed time at `timestamp`.
    var elapsed: Double
    var timestamp: Date

    func elapsed(at date: Date) -> Double {
        var value = elapsed
        if isPlaying {
            value += date.timeIntervalSince(timestamp) * (rate == 0 ? 1 : rate)
        }
        value = max(value, 0)
        return duration > 0 ? min(value, duration) : value
    }

    func progress(at date: Date) -> Double {
        duration > 0 ? elapsed(at: date) / duration : 0
    }
}

enum NowPlayingSource: String {
    case disconnected, mediaRemote, appleScript

    var title: String {
        switch self {
        case .disconnected: return "Not connected"
        case .mediaRemote: return "All apps (MediaRemote)"
        case .appleScript: return "Music and Spotify (AppleScript)"
        }
    }
}

/// Collects stdout bytes from the adapter process and splits them into lines.
/// Only touched from the file handle's serial callback queue.
private final class LineBuffer: @unchecked Sendable {
    private var data = Data()

    func append(_ chunk: Data) -> [Data] {
        data.append(chunk)
        var lines: [Data] = []
        while let newline = data.firstIndex(of: 0x0A) {
            lines.append(data.subdata(in: data.startIndex..<newline))
            data = data.subdata(in: data.index(after: newline)..<data.endIndex)
        }
        return lines
    }
}

/// Reads what's playing on the Mac and controls playback.
///
/// Primary source: the bundled MediaRemoteAdapter, run through /usr/bin/perl
/// (which macOS still allows to use MediaRemote since 15.4). It sees music
/// *and* videos from every app, including YouTube in Safari or Chrome.
/// Fallback: AppleScript for Music and Spotify.
@MainActor
final class NowPlayingService: ObservableObject {
    static let shared = NowPlayingService()

    @Published private(set) var info: NowPlayingInfo?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var appName: String = ""
    @Published private(set) var appIcon: NSImage?
    @Published private(set) var source: NowPlayingSource = .disconnected
    @Published private(set) var statusMessage = "Starting…"

    private var adapterProcess: Process?
    private var adapterState: [String: Any] = [:]
    private var artworkKey = 0
    private var restartAttempts = 0
    private var pollTimer: Timer?
    private var helperProcesses = Set<Process>()
    private var lastAppleScriptArtworkKey = ""

    private struct ScriptPlayer {
        let bundleID: String
        let name: String
    }

    private let scriptPlayers = [
        ScriptPlayer(bundleID: "com.apple.Music", name: "Music"),
        ScriptPlayer(bundleID: "com.spotify.client", name: "Spotify")
    ]

    private init() {}

    // MARK: Lifecycle

    var adapterURLs: (script: URL, framework: URL)? {
        guard let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let frameworks = Bundle.main.privateFrameworksURL else { return nil }
        let framework = frameworks.appendingPathComponent("MediaRemoteAdapter.framework")
        guard FileManager.default.fileExists(atPath: framework.path) else { return nil }
        return (script, framework)
    }

    func start() {
        // For videos Tact plays songs of its own (`DemoStage`).
        if DemoStage.isOn { return DemoStage.play(0) }
        restart()
    }

    func demo(_ info: NowPlayingInfo, artwork: NSImage?) {
        self.info = info
        self.artwork = artwork
        updateApp(bundleID: info.bundleID)
    }

    func restart() {
        stopAll()
        restartAttempts = 0
        switch TactModel.shared.config.general.nowPlayingSource {
        case .automatic:
            if !startAdapter() { startAppleScript() }
        case .mediaRemote:
            if !startAdapter() {
                source = .disconnected
                statusMessage = "The MediaRemote adapter isn't in this build. Build Tact with build.sh."
            }
        case .appleScript:
            startAppleScript()
        }
    }

    /// Ends everything, the adapter process included (when Tact quits).
    func stop() {
        stopAll()
    }

    /// Adapters left behind by an earlier Tact that did not get to end them (a crash, a forced quit).
    private func endStrayAdapters(script: URL) {
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-axo", "pid=,ppid=,command="]
        let pipe = Pipe()
        ps.standardOutput = pipe
        guard (try? ps.run()) != nil else { return }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        ps.waitUntilExit()
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            // Only orphans (their parent is gone, so launchd took them) running our own script.
            guard parts.count == 3, parts[1] == "1", parts[2].contains(script.path), let pid = pid_t(parts[0]) else { continue }
            kill(pid, SIGTERM)
        }
    }

    private func stopAll() {
        if let process = adapterProcess {
            process.terminationHandler = nil
            if process.isRunning { process.terminate() }
        }
        adapterProcess = nil
        adapterState = [:]
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: MediaRemote adapter

    @discardableResult
    private func startAdapter() -> Bool {
        guard let urls = adapterURLs else { return false }
        endStrayAdapters(script: urls.script)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [urls.script.path, urls.framework.path, "stream", "--micros", "--debounce=60"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let buffer = LineBuffer()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            let lines = buffer.append(chunk)
            guard !lines.isEmpty, let service = self else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    for line in lines { service.handleAdapterLine(line) }
                }
            }
        }
        process.terminationHandler = { [weak self] finished in
            let status = finished.terminationStatus
            guard let service = self else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { service.adapterDidExit(finished, status: status) }
            }
        }

        do {
            try process.run()
        } catch {
            statusMessage = "Couldn't start the MediaRemote adapter: \(error.localizedDescription)"
            return false
        }
        adapterProcess = process
        source = .mediaRemote
        statusMessage = "Reading music and videos from all apps."
        return true
    }

    private func adapterDidExit(_ process: Process, status: Int32) {
        guard process === adapterProcess else { return }
        adapterProcess = nil
        restartAttempts += 1
        if restartAttempts <= 3 {
            statusMessage = "The adapter stopped (code \(status)). Restarting…"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.adapterProcess == nil, self.source == .mediaRemote else { return }
                    if !self.startAdapter() { self.startAppleScript() }
                }
            }
        } else if TactModel.shared.config.general.nowPlayingSource == .automatic {
            startAppleScript()
            statusMessage = "MediaRemote isn't available on this Mac. Using Music and Spotify instead."
        } else {
            source = .disconnected
            statusMessage = "MediaRemote isn't available on this Mac."
        }
    }

    private func handleAdapterLine(_ line: Data) {
        guard source == .mediaRemote,
              !line.isEmpty,
              let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              (object["type"] as? String) == "data",
              let payload = object["payload"] as? [String: Any] else { return }

        if (object["diff"] as? Bool) == true {
            for (key, value) in payload {
                if value is NSNull {
                    adapterState.removeValue(forKey: key)
                } else {
                    adapterState[key] = value
                }
            }
        } else {
            adapterState = payload
        }
        applyAdapterState()
    }

    private func applyAdapterState() {
        let state = adapterState
        guard let title = state["title"] as? String, !title.isEmpty else {
            clear()
            return
        }
        let playing = state["playing"] as? Bool ?? false
        let bundle = (state["parentApplicationBundleIdentifier"] as? String) ?? (state["bundleIdentifier"] as? String)
        let micros = 1_000_000.0
        let timestamp = (state["timestampEpochMicros"] as? Double).map { Date(timeIntervalSince1970: $0 / micros) } ?? Date()
        let next = NowPlayingInfo(
            title: title,
            artist: state["artist"] as? String ?? "",
            album: state["album"] as? String ?? "",
            bundleID: bundle,
            isPlaying: playing,
            rate: (state["playbackRate"] as? Double) ?? (playing ? 1 : 0),
            duration: ((state["durationMicros"] as? Double) ?? 0) / micros,
            elapsed: ((state["elapsedTimeMicros"] as? Double) ?? 0) / micros,
            timestamp: timestamp
        )
        if next != info { info = next }
        updateApp(bundleID: bundle)

        if let encoded = state["artworkData"] as? String {
            let key = encoded.hashValue
            if key != artworkKey {
                artworkKey = key
                if let data = Data(base64Encoded: encoded), let image = NSImage(data: data) {
                    artwork = image
                }
            }
        } else if artworkKey != 0 {
            artworkKey = 0
            artwork = nil
        }
    }

    private func runAdapter(_ arguments: [String]) {
        guard !DemoStage.isOn, let urls = adapterURLs else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [urls.script.path, urls.framework.path] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            guard let service = self else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { _ = service.helperProcesses.remove(finished) }
            }
        }
        do {
            try process.run()
            helperProcesses.insert(process)
        } catch {
            statusMessage = "Couldn't send the command: \(error.localizedDescription)"
        }
    }

    // MARK: AppleScript fallback (Music and Spotify)

    private func startAppleScript() {
        stopAll()
        source = .appleScript
        statusMessage = "Reading Music and Spotify. Allow Automation access when macOS asks."
        pollAppleScript()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollAppleScript() }
        }
    }

    private func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private func pollAppleScript() {
        guard source == .appleScript else { return }
        for player in scriptPlayers where isRunning(player.bundleID) {
            if let result = queryPlayer(player) {
                if result != info { info = result }
                updateApp(bundleID: player.bundleID)
                let key = player.bundleID + result.title + result.album
                if key != lastAppleScriptArtworkKey {
                    lastAppleScriptArtworkKey = key
                    loadArtwork(for: player)
                }
                return
            }
        }
        clear()
    }

    private func queryPlayer(_ player: ScriptPlayer) -> NowPlayingInfo? {
        let source = """
        tell application "\(player.name)"
            if player state is stopped then return ""
            set sep to character id 30
            set t to current track
            return (name of t) & sep & (artist of t) & sep & (album of t) & sep & ((duration of t) as text) & sep & ((player position) as text) & sep & ((player state) as text)
        end tell
        """
        guard let output = runScript(source), !output.isEmpty else { return nil }
        let parts = output.components(separatedBy: "\u{1E}")
        guard parts.count >= 6 else { return nil }
        func number(_ text: String) -> Double {
            Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0
        }
        var duration = number(parts[3])
        if player.bundleID == "com.spotify.client" { duration /= 1000 }
        let playing = parts[5].lowercased().contains("play")
        return NowPlayingInfo(
            title: parts[0],
            artist: parts[1],
            album: parts[2],
            bundleID: player.bundleID,
            isPlaying: playing,
            rate: playing ? 1 : 0,
            duration: duration,
            elapsed: number(parts[4]),
            timestamp: Date()
        )
    }

    private func loadArtwork(for player: ScriptPlayer) {
        if player.bundleID == "com.apple.Music" {
            let script = NSAppleScript(source: "tell application \"Music\" to get data of artwork 1 of current track")
            var error: NSDictionary?
            if let descriptor = script?.executeAndReturnError(&error), let image = NSImage(data: descriptor.data) {
                artwork = image
            } else {
                artwork = nil
            }
        } else if let urlString = runScript("tell application \"Spotify\" to get artwork url of current track"),
                  let url = URL(string: urlString) {
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let service = self else { return }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { service.artwork = NSImage(data: data) }
                }
            }.resume()
        }
    }

    @discardableResult
    private func runScript(_ source: String) -> String? {
        if DemoStage.isOn { return nil }
        guard let script = NSAppleScript(source: source) else { return nil }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.stringValue
    }

    // MARK: Shared helpers

    private func clear() {
        if info != nil { info = nil }
        if artwork != nil { artwork = nil }
        artworkKey = 0
        lastAppleScriptArtworkKey = ""
    }

    private func updateApp(bundleID: String?) {
        guard let bundleID else { return }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            if appName != bundleID { appName = bundleID }
            return
        }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        if name != appName {
            appName = name
            appIcon = NSWorkspace.shared.icon(forFile: url.path)
        }
    }

    // MARK: Commands

    private enum Command {
        case play, pause, next, previous

        var mediaRemoteID: Int {
            switch self {
            case .play: return 0
            case .pause: return 1
            case .next: return 4
            case .previous: return 5
            }
        }

        var appleScript: String {
            switch self {
            case .play: return "play"
            case .pause: return "pause"
            case .next: return "next track"
            case .previous: return "previous track"
            }
        }
    }

    func togglePlayPause() {
        let playing = info?.isPlaying ?? false
        send(playing ? .pause : .play)
        if var current = info {
            current.elapsed = current.elapsed(at: Date())
            current.timestamp = Date()
            current.isPlaying.toggle()
            info = current
        }
    }

    /// Jumps to a moment of the song, in seconds.
    func seek(to seconds: Double) {
        guard var current = info else { return }
        switch source {
        case .mediaRemote:
            // The adapter counts in microseconds.
            runAdapter(["seek", String(Int(seconds * 1_000_000))])
        case .appleScript, .disconnected:
            guard let player = scriptPlayers.first(where: { $0.bundleID == current.bundleID && isRunning($0.bundleID) }) else { return }
            runScript("tell application \"\(player.name)\" to set player position to \(String(format: "%.2f", seconds))")
        }
        current.elapsed = seconds
        current.timestamp = Date()
        info = current
    }

    func next() { send(.next) }
    func previous() { send(.previous) }

    private func send(_ command: Command) {
        switch source {
        case .mediaRemote:
            runAdapter(["send", String(command.mediaRemoteID)])
        case .appleScript, .disconnected:
            let bundle = info?.bundleID
            if let player = scriptPlayers.first(where: { $0.bundleID == bundle && isRunning($0.bundleID) })
                ?? scriptPlayers.first(where: { isRunning($0.bundleID) }) {
                runScript("tell application \"\(player.name)\" to \(command.appleScript)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    MainActor.assumeIsolated { self?.pollAppleScript() }
                }
            } else if adapterURLs != nil {
                runAdapter(["send", String(command.mediaRemoteID)])
            }
        }
    }

    func openSourceApp() {
        guard let id = info?.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}
