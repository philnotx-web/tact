import AppKit
import AVFoundation
import CoreMedia
import ScreenCaptureKit
import CVirtualDisplay

// tact-capture: records real videos of Tact for the website.
//
//   tact-capture scenes
//   tact-capture record intro,themes --out captures [--size 2560x1440] [--main]
//                [--cursor on|off] [--fps 60] [--codec hevc|prores] [--bitrate 90]
//   tact-capture display [--size 2560x1440] [--seconds 20]
//
// Tact has to run in demo mode:  ./build.sh --dev && open --env TACT_DEMO=1 build/Tact.app
//
// By default the recording happens on an invisible Retina display (twice the
// pixels of the size given), so the videos stay sharp when the website zooms in.
// Only Tact and the wallpaper are recorded: no other windows, and the menu bar only in
// the scene "menubar". That one shows the items of other apps too: cut them off.

let sceneInfo: [(name: String, cursor: Bool, about: String)] = [
    ("intro", true, "Dock slides in, the pointer runs along the apps (magnify, names)"),
    ("appear", false, "every appear animation: slide, bounce, pop, float, fade"),
    ("themes", false, "the Dock in its ten themes: glass, ghost, keys, cyber …"),
    ("widgets", true, "hover the widgets, open the Now Playing card, drag a widget"),
    ("rearrange", true, "Now Playing moves in between the apps, two widgets are swapped"),
    ("menu", true, "right-click Finder: its places, the menu opens to the right"),
    ("quit", true, "an app quits: its icon dissolves, sinks, fades (uses Calculator)"),
    ("studio", false, "the Tact window page by page, themes change the Dock live"),
    ("wallpaper", false, "the wallpaper changes and the Dock takes on its color"),
    ("snap", false, "a window fills left, right, everything, always above the Dock"),
    ("tour", true, "slowly along the whole Dock: apps magnify, every widget hovered (best with --main)"),
    ("cards", true, "Claude Limits, Crypto and Now Playing open their cards (best with --main)"),
    ("clock", false, "the desktop clock: every style, then every texture (--main)"),
    ("ambience", false, "dust, snow, embers, fireflies, waves, fish (--main)"),
    ("desktop", false, "nine quiet seconds of the desktop with all its widgets (--main)"),
    ("deskhover", true, "the pointer visits every widget on the desktop (--main)"),
    ("volume", true, "drag the volume tile down, up and back (no sound is played)"),
    ("hero", true, "pearl: the Dock bounces in, the pointer runs along the apps, the song changes"),
    ("run", true, "there and back along the whole Dock at an even pace"),
    ("looks", false, "every look, each on a wallpaper that suits it"),
    ("motion", true, "the 3D icons: every way they answer the pointer"),
    ("sorting", true, "an app is moved, another one is dragged out of the Dock"),
    ("volumes", true, "the volume tile in eight styles, each dragged once"),
    ("desk", true, "the 3D models on the desktop, one after the other"),
    ("layout", true, "your own Dock and desktop, with songs and numbers of the stage"),
    ("layoutsea", true, "the same on a wallpaper of ours"),
    ("start", true, "the opening of the website: your own desktop, once along the Dock, then quiet"),
    ("owncards", true, "your own Dock: song, volume, Claude Limits and lyrics open their cards"),
    ("ownvolume", true, "your own Dock: the volume tile in five styles, each dragged once"),
    ("ownlooks", false, "looks on your own setup, then one put together by hand"),
    ("ownambience", false, "the six effects with your own clock and widgets, on the dark wallpaper"),
    ("ownstudio", false, "the Tact window page by page on your own setup"),
    ("menubar", true, "Tact's items in the menu bar, a card and the menu (records the menu bar)"),
    ("clocks", false, "the clock: bodies, gradients, textures; it turns with the pointer"),
]

struct Options {
    var scenes: [String] = []
    var out = URL(fileURLWithPath: "captures", isDirectory: true)
    var width = 2560
    var height = 1440
    var useMain = false
    var cursor: Bool? = nil
    var fps = 60
    var codec = "hevc"
    var bitrate = 90
    var seconds: Double? = nil
}

enum CaptureError: Error, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self { case .message(let text): return text }
    }
}

func fail(_ text: String) -> Never {
    FileHandle.standardError.write((text + "\n").data(using: .utf8)!)
    exit(1)
}

func sleep(_ seconds: Double) async {
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
}

// MARK: - Talking to Tact

/// Commands go out as distributed notifications; Tact answers the same way.
final class TactLink: NSObject {
    private var waiting: [(prefix: String, continuation: CheckedContinuation<String, Error>)] = []

    override init() {
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(received(_:)),
            name: Notification.Name("app.tact.demo.state"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func received(_ note: Notification) {
        let text = note.object as? String ?? ""
        if text.hasPrefix("error:") {
            let all = waiting
            waiting.removeAll()
            all.forEach { $0.continuation.resume(throwing: CaptureError.message("Tact: " + text.dropFirst(6))) }
            return
        }
        if let index = waiting.firstIndex(where: { text.hasPrefix($0.prefix) }) {
            waiting.remove(at: index).continuation.resume(returning: text)
        }
    }

    func send(_ command: String) {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("app.tact.demo.command"), object: command, userInfo: nil, deliverImmediately: true
        )
    }

    @MainActor
    func request(_ command: String, expect prefix: String, timeout: Double) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            waiting.append((prefix, continuation))
            send(command)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self, let index = self.waiting.firstIndex(where: { $0.prefix == prefix }) else { return }
                self.waiting.remove(at: index).continuation.resume(
                    throwing: CaptureError.message("Tact did not answer “\(command)” within \(Int(timeout)) s")
                )
            }
        }
    }
}

// MARK: - The invisible Retina display

func activeDisplays() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    CGGetActiveDisplayList(0, nil, &count)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    CGGetActiveDisplayList(count, &ids, &count)
    return ids
}

func describe(_ id: CGDirectDisplayID) -> String {
    guard let mode = CGDisplayCopyDisplayMode(id) else { return "display \(id)" }
    return "display \(id): \(mode.width)×\(mode.height) pt, \(mode.pixelWidth)×\(mode.pixelHeight) px, \(Int(mode.refreshRate)) Hz"
}

func makeRetinaDisplay(width: Int, height: Int) async throws -> CGDirectDisplayID {
    // macOS can hold on to a display's number for a while after it is gone, so
    // take turns among a few serial numbers (few, so its display list stays short).
    let first = Int(Date().timeIntervalSince1970) % 12
    var id: CGDirectDisplayID = 0
    for attempt in 0..<12 where id == 0 {
        let serial = UInt32((first + attempt) % 12 + 2)
        id = tact_virtual_display_create("Tact Capture", UInt32(width), UInt32(height), 60, serial)
    }
    guard id != 0 else { throw CaptureError.message("macOS did not create the virtual display") }
    for _ in 0..<50 where !activeDisplays().contains(id) { await sleep(0.1) }
    guard activeDisplays().contains(id) else { throw CaptureError.message("the virtual display did not come up") }

    // Pick the Retina mode: the size in points with twice the pixels.
    let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
    let modes = (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode]) ?? []
    if let current = CGDisplayCopyDisplayMode(id), current.width == width, current.pixelWidth == width * 2 {
        return id
    }
    if let retina = modes.first(where: { $0.width == width && $0.height == height && $0.pixelWidth == width * 2 }) {
        var config: CGDisplayConfigRef?
        CGBeginDisplayConfiguration(&config)
        CGConfigureDisplayWithDisplayMode(config, id, retina, nil)
        CGCompleteDisplayConfiguration(config, .forSession)
        await sleep(0.8)
    } else {
        let list = modes.map { "\($0.width)×\($0.height)@\($0.pixelWidth)" }.joined(separator: ", ")
        print("  no Retina mode \(width)×\(height) offered, modes: \(list)")
    }
    return id
}

// MARK: - Recording one scene

/// Its state is only touched on `queue` (and before the stream starts).
final class SceneRecorder: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let queue = DispatchQueue(label: "app.tact.capture.frames")
    private var stream: SCStream?
    private var started = false
    private var lastSample: CMSampleBuffer?
    private var firstFrame: CheckedContinuation<Void, Never>?
    private(set) var frames = 0
    /// Host clock of the first picture, to line the video up with Tact's own notes.
    private(set) var firstTime = 0.0
    private(set) var streamError: Error?

    init(url: URL, width: Int, height: Int, options: Options) throws {
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let color: [String: Any] = [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ]
        var settings: [String: Any] = [
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: color,
        ]
        if options.codec == "prores" {
            settings[AVVideoCodecKey] = AVVideoCodecType.proRes422HQ
        } else {
            settings[AVVideoCodecKey] = AVVideoCodecType.hevc
            settings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: options.bitrate * 1_000_000,
                AVVideoExpectedSourceFrameRateKey: options.fps,
                AVVideoMaxKeyFrameIntervalKey: options.fps,
            ]
        }
        input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        guard writer.canAdd(input) else { throw CaptureError.message("the video writer refused these settings") }
        writer.add(input)
        super.init()
    }

    func start(display: SCDisplay, without others: [SCRunningApplication], shade: [SCWindow], pixelWidth: Int, pixelHeight: Int, cursor: Bool, menuBar: Bool, fps: Int) async throws {
        // Everything but the others: a stream of only the wanted apps loses windows that lie
        // see-through over the whole screen (the ambience).
        let filter = SCContentFilter(display: display, excludingApplications: others, exceptingWindows: menuBar ? [] : shade)
        if #available(macOS 14.2, *) { filter.includeMenuBar = menuBar }
        let config = SCStreamConfiguration()
        config.width = pixelWidth
        config.height = pixelHeight
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
        config.showsCursor = cursor
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.sRGB
        config.queueDepth = 8
        config.scalesToFit = false
        config.captureResolution = .best
        config.backgroundColor = .black

        writer.startWriting()
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        self.stream = stream
        try await stream.startCapture()
    }

    /// Waits until the first complete picture has arrived; false if none came in time.
    func waitForFirstFrame(timeout: Double) async -> Bool {
        queue.asyncAfter(deadline: .now() + timeout) {
            self.firstFrame?.resume()
            self.firstFrame = nil
        }
        await withCheckedContinuation { continuation in
            queue.async {
                if self.started { continuation.resume() } else { self.firstFrame = continuation }
            }
        }
        return queue.sync { started }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: raw) == .complete else { return }
        if !started {
            writer.startSession(atSourceTime: sampleBuffer.presentationTimeStamp)
            started = true
            firstTime = sampleBuffer.presentationTimeStamp.seconds
            firstFrame?.resume()
            firstFrame = nil
        }
        if input.isReadyForMoreMediaData, input.append(sampleBuffer) { frames += 1 }
        lastSample = sampleBuffer
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        streamError = error
    }

    /// Stops and writes the file. The picture stays on until the very end,
    /// even when nothing moved in the last moments (no new frames then).
    func stop() async {
        try? await stream?.stopCapture()
        let end = CMClockGetTime(CMClockGetHostTimeClock())
        queue.sync {
            guard let last = lastSample, input.isReadyForMoreMediaData else { return }
            var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: end, decodeTimeStamp: .invalid)
            var copy: CMSampleBuffer?
            CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: last, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleBufferOut: &copy)
            if let copy, last.presentationTimeStamp < end { input.append(copy) }
        }
        input.markAsFinished()
        await writer.finishWriting()
    }
}

// MARK: - Commands

func parse(_ arguments: [String]) -> (command: String, options: Options) {
    var options = Options()
    var rest = arguments.dropFirst()
    let command = rest.popFirst() ?? "help"
    func value(_ flag: String) -> String {
        guard let value = rest.popFirst() else { fail("\(flag) needs a value") }
        return value
    }
    while let argument = rest.popFirst() {
        switch argument {
        case "--out": options.out = URL(fileURLWithPath: value(argument), isDirectory: true)
        case "--size":
            let parts = value(argument).split(separator: "x").compactMap { Int($0) }
            guard parts.count == 2 else { fail("--size looks like 2560x1440") }
            options.width = parts[0]
            options.height = parts[1]
        case "--main": options.useMain = true
        case "--cursor": options.cursor = value(argument) == "on"
        case "--fps": options.fps = Int(value(argument)) ?? 60
        case "--codec": options.codec = value(argument)
        case "--bitrate": options.bitrate = Int(value(argument)) ?? 90
        case "--seconds": options.seconds = Double(value(argument))
        default:
            if argument.hasPrefix("--") { fail("unknown option \(argument)") }
            options.scenes += argument.split(separator: ",").map(String.init)
        }
    }
    if options.scenes == ["all"] { options.scenes = sceneInfo.map(\.name) }
    return (command, options)
}

@MainActor
func runDisplay(_ options: Options) async throws {
    let id = try await makeRetinaDisplay(width: options.width, height: options.height)
    print("✓ " + describe(id))
    if let seconds = options.seconds {
        await sleep(seconds)
    } else {
        print("  stays until Ctrl-C")
        while true { await sleep(3600) }
    }
    tact_virtual_display_destroy()
}

func screenIsLocked() -> Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    return (session?["CGSSessionScreenIsLocked"] as? Bool) == true
}

/// Records the scenes, or with `rehearse` only plays them (to try a scene first).
@MainActor
func runRecord(_ options: Options, rehearse: Bool = false) async throws {
    guard !options.scenes.isEmpty else { fail("which scenes? (tact-capture scenes)") }
    for scene in options.scenes where !sceneInfo.contains(where: { $0.name == scene }) {
        fail("unknown scene \(scene)")
    }
    if !rehearse {
        guard !screenIsLocked() else { fail("the Mac is locked: macOS shows nothing to record until it is unlocked") }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            fail("needs Screen Recording access (System Settings → Privacy & Security)")
        }
    }

    let link = TactLink()
    do {
        _ = try await link.request("ping", expect: "pong", timeout: 3)
    } catch {
        fail("Tact is not running in demo mode. Start it with: ./build.sh --dev && open --env TACT_DEMO=1 build/Tact.app")
    }
    try FileManager.default.createDirectory(at: options.out, withIntermediateDirectories: true)

    let displayID: CGDirectDisplayID
    if options.useMain {
        displayID = CGMainDisplayID()
    } else {
        displayID = try await makeRetinaDisplay(width: options.width, height: options.height)
    }
    print("→ " + describe(displayID))

    // Ctrl-C: everything back first.
    signal(SIGINT, SIG_IGN)
    let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
    interrupt.setEventHandler {
        link.send("unplace")
        tact_virtual_display_destroy()
        print("\nstopped")
        exit(130)
    }
    interrupt.resume()

    _ = try await link.request("place:\(displayID)", expect: "placed", timeout: 15)
    await sleep(1.5) // the wallpaper fades in

    defer { tact_virtual_display_destroy() }
    do {
        for scene in options.scenes {
            if rehearse {
                let began = Date()
                _ = try await link.request("prepare:\(scene)", expect: "prepared:\(scene)", timeout: 15)
                _ = try await link.request("play:\(scene)", expect: "done:\(scene)", timeout: 180)
                print(String(format: "✓ %@ played, %.1f s", scene, Date().timeIntervalSince(began)))
            } else {
                try await record(scene, on: displayID, link: link, options: options)
            }
        }
    } catch {
        _ = try? await link.request("unplace", expect: "unplaced", timeout: 10)
        throw error
    }
    _ = try? await link.request("unplace", expect: "unplaced", timeout: 10)
}

@MainActor
func record(_ scene: String, on displayID: CGDirectDisplayID, link: TactLink, options: Options) async throws {
    _ = try await link.request("prepare:\(scene)", expect: "prepared:\(scene)", timeout: 15)

    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
        throw CaptureError.message("display \(displayID) is not available for recording")
    }
    // Tact, and whoever draws the wallpaper (the windows below the desktop icons).
    let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))
    var bundleIDs: Set<String> = ["app.tact.mac"]
    for window in content.windows where window.windowLayer <= desktopLevel && window.frame.intersects(display.frame) {
        if let id = window.owningApplication?.bundleIdentifier { bundleIDs.insert(id) }
    }
    // macOS 27 draws the whole menu bar in one window of its own, with every app's items in it.
    let menuBar = scene == "menubar"
    if menuBar { bundleIDs.formUnion(["com.apple.MenuBarAgent", "com.apple.controlcenter", "com.apple.systemuiserver"]) }
    let apps = content.applications.filter { bundleIDs.contains($0.bundleIdentifier) }
    let others = content.applications.filter { !bundleIDs.contains($0.bundleIdentifier) }

    // On a bright wallpaper macOS 27 lays a dark blur under the menu bar, over Tact's widgets.
    let shade = content.windows.filter { $0.title == "underbelly" }

    let mode = CGDisplayCopyDisplayMode(displayID)
    let scale = mode.map { Double($0.pixelWidth) / Double($0.width) } ?? 1
    let pixelWidth = Int(Double(display.width) * scale)
    let pixelHeight = Int(Double(display.height) * scale)
    let cursor = options.cursor ?? (sceneInfo.first { $0.name == scene }?.cursor ?? false)

    let url = options.out.appendingPathComponent("\(scene).mov")
    let recorder = try SceneRecorder(url: url, width: pixelWidth, height: pixelHeight, options: options)
    try await recorder.start(display: display, without: others, shade: shade, pixelWidth: pixelWidth, pixelHeight: pixelHeight, cursor: cursor, menuBar: menuBar, fps: options.fps)
    guard await recorder.waitForFirstFrame(timeout: 5) else {
        await recorder.stop()
        throw CaptureError.message("no picture arrived for \(scene)")
    }
    await sleep(0.4)
    let began = Date()
    _ = try await link.request("play:\(scene)", expect: "done:\(scene)", timeout: 180)
    await sleep(0.5)
    await recorder.stop()

    let start = String(format: "{\"first\": %.6f}\n", recorder.firstTime)
    try? start.write(to: options.out.appendingPathComponent("\(scene).start.json"), atomically: true, encoding: .utf8)

    if let error = recorder.streamError { throw CaptureError.message("recording \(scene) stopped: \(error)") }
    let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    print(String(format: "✓ %@  %.1f s, %d frames, %d×%d, %.0f MB → %@",
                 scene, Date().timeIntervalSince(began) + 0.9, recorder.frames, pixelWidth, pixelHeight,
                 Double(size) / 1_000_000, url.path))
    print("  recorded: " + apps.map(\.applicationName).sorted().joined(separator: ", "))
}

func printHelp() {
    print("""
    tact-capture – real videos of Tact for the website

      tact-capture scenes                     list the scenes
      tact-capture record <scene,…|all> [--out DIR] [--size 2560x1440] [--main]
                          [--cursor on|off] [--fps 60] [--codec hevc|prores] [--bitrate 90]
      tact-capture rehearse <scene,…>         play scenes without recording
      tact-capture display [--size 2560x1440] [--seconds 20]   only make the Retina display

    Tact must run in demo mode first:  ./build.sh --dev && open --env TACT_DEMO=1 build/Tact.app
    """)
}

// The main thread runs a run loop: distributed notifications need one.
let (command, options) = parse(CommandLine.arguments)
Task { @MainActor in
    do {
        switch command {
        case "scenes":
            for scene in sceneInfo { print("  \(scene.name.padding(toLength: 9, withPad: " ", startingAt: 0)) \(scene.about)") }
        case "display":
            try await runDisplay(options)
        case "record":
            try await runRecord(options)
        case "rehearse":
            try await runRecord(options, rehearse: true)
        default:
            printHelp()
        }
        exit(0)
    } catch {
        fail("✗ \(error)")
    }
}
RunLoop.main.run()
