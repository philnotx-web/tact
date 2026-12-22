import AppKit
import Metal
import QuartzCore
import simd

/// Tells the 3D bodies on the desktop when the pointer moves, so they can turn to it.
@MainActor
final class PointerWatch {
    static let shared = PointerWatch()
    private var listeners: [ObjectIdentifier: () -> Void] = [:]
    private var monitors: [Any] = []

    func add(_ owner: AnyObject, _ action: @escaping () -> Void) {
        listeners[ObjectIdentifier(owner)] = action
        guard monitors.isEmpty else { return }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in self?.moved() }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in self?.moved(); return event }) { monitors.append(m) }
    }

    func remove(_ owner: AnyObject) {
        listeners[ObjectIdentifier(owner)] = nil
        if listeners.isEmpty {
            monitors.forEach(NSEvent.removeMonitor)
            monitors = []
        }
    }

    private func moved() { listeners.values.forEach { $0() } }
}

/// Puts frames on the screen away from the main thread. The screen hands out a new
/// picture only when it has shown the last one, and behind other windows that can take a
/// second: that wait must never hold up the Dock. Only the newest frame counts.
final class SculptPresenter: @unchecked Sendable {
    let layer: CAMetalLayer
    /// The screen takes pictures again after a pause.
    var onResume: (@MainActor () -> Void)?
    private let queue = DispatchQueue(label: "app.tact.sculpt.present", qos: .userInteractive)
    private let lock = NSLock()
    private var next: SculptEngine.Frame?
    private var busy = false
    private var waiting = false

    init(layer: CAMetalLayer) { self.layer = layer }

    /// The screen takes no pictures right now: the view is behind other windows.
    var stalled: Bool { lock.withLock { waiting } }

    func show(_ frame: SculptEngine.Frame) {
        lock.withLock {
            next = frame
            guard !busy else { return }
            busy = true
            queue.async { self.work() }
        }
    }

    private func work() {
        var misses = 0
        while true {
            let frame: SculptEngine.Frame? = lock.withLock {
                defer { next = nil }
                if next == nil { busy = false }
                return next
            }
            guard let frame else { return }
            let shown = autoreleasepool { SculptEngine.shared?.present(frame, on: layer) ?? true }
            if shown {
                misses = 0
                let resumed = lock.withLock { () -> Bool in
                    defer { waiting = false }
                    return waiting
                }
                if resumed { DispatchQueue.main.async { MainActor.assumeIsolated { self.onResume?() } } }
            } else {
                // The picture waits for its place on the screen: the clock must be right
                // once the windows are gone. After a while only a new one tries again.
                misses += 1
                lock.withLock {
                    waiting = true
                    guard next == nil else { return }
                    if misses < 60 { next = frame } else { waiting = false }
                }
                Thread.sleep(forTimeInterval: 0.25)
            }
        }
    }
}

/// A view drawn by the 3D engine. It draws only when something moves: frames stop when
/// the body has come to rest, when windows cover it, and while Tact saves power.
@MainActor
class SculptLayerView: NSView {
    private var timer: Timer?
    private var last = 0.0
    private var observers: [NSObjectProtocol] = []
    private var powerObserver: AnyObject?
    private var presenter: SculptPresenter?
    private var pixels = CGSize.zero
    /// Frames per second while moving. The screen may run at 240; a slow turn needs 30.
    var fps: Double = 30 {
        didSet { if fps != oldValue, timer != nil { rest(); wake() } }
    }
    /// Turns to the pointer.
    var follows = false { didSet { if follows != oldValue { watch() } } }
    /// Set by SwiftUI when windows cover the widget.
    var covered = false { didSet { if covered != oldValue { covered ? rest() : wake() } } }
    /// The pointer as the bodies see it: in screen points, a moment behind.
    private(set) var gaze: CGPoint?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        layer.device = SculptEngine.shared?.device
        layer.pixelFormat = SculptEngine.format
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.maximumDrawableCount = 3
        layer.allowsNextDrawableTimeout = true
        let presenter = SculptPresenter(layer: layer)
        presenter.onResume = { [weak self] in self?.wake() }
        self.presenter = presenter
        return layer
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: For subclasses

    /// Moves things on by `dt` seconds; false when all is at rest.
    func advance(_ dt: Double) -> Bool { false }
    /// Ends whatever is under way at once: nobody is watching any more.
    func settle() {}
    /// What to draw now.
    func picture(size: SIMD2<Float>, scale: Float) -> SculptEngine.Frame? { nil }

    // MARK: Frames

    var canMove: Bool {
        guard let window, !covered, presenter?.stalled != true, !PowerState.shared.reduced else { return false }
        return window.occlusionState.contains(.visible)
    }

    func wake() {
        guard timer == nil, canMove else { return }
        last = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1 / fps, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.2 / fps
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func rest() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard canMove else { rest(); settle(); render(); return }
        let now = CACurrentMediaTime()
        let dt = min(now - last, 0.1)
        last = now
        var moving = false
        if follows { moving = look(dt) }
        moving = advance(dt) || moving
        render()
        if !moving { rest() }
    }

    /// The gaze glides after the pointer. True while it is on its way.
    private func look(_ dt: Double) -> Bool {
        let target = NSEvent.mouseLocation
        guard let from = gaze else { gaze = target; return true }
        let k = 1 - exp(-dt * 6)
        let next = CGPoint(x: from.x + (target.x - from.x) * k, y: from.y + (target.y - from.y) * k)
        gaze = next
        return abs(target.x - next.x) + abs(target.y - next.y) > 1.5
    }

    /// Yaw and pitch for a body at `point` (in this view) that looks at the pointer.
    func facing(_ point: CGPoint, strength: CGFloat = 1) -> (yaw: Float, pitch: Float) {
        guard follows, let gaze, let window, let screen = window.screen else { return (0, 0) }
        let at = window.convertPoint(toScreen: convert(point, to: nil))
        let reach = screen.frame.width * 0.45
        func soft(_ x: CGFloat) -> CGFloat { x / (1 + abs(x)) * 1.6 }
        return (Float(soft((gaze.x - at.x) / reach) * 0.42 * strength), Float(-soft((gaze.y - at.y) / reach) * 0.42 * strength))
    }

    func render() {
        guard SculptEngine.shared != nil, let presenter, bounds.width > 1, bounds.height > 1, pixels.width > 1,
              var frame = picture(size: SIMD2(Float(bounds.width), Float(bounds.height)), scale: Float(presenter.layer.contentsScale)) else { return }
        frame.pixels = pixels
        presenter.show(frame)
    }

    override func layout() {
        super.layout()
        let scale = window?.backingScaleFactor ?? 2
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard size.width > 1, size.height > 1 else { return }
        if layer?.contentsScale != scale || pixels != size {
            layer?.contentsScale = scale
            pixels = size
            render()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        rest()
        watch()
        guard let window else { return }
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.render()
                self?.wake()
            }
        })
        powerObserver = PowerState.shared.$reduced.sink { [weak self] reduced in
            if !reduced { DispatchQueue.main.async { self?.wake() } }
        }
        needsLayout = true
        render()
        wake()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    private func watch() {
        if follows, window != nil {
            PointerWatch.shared.add(self) { [weak self] in self?.wake() }
        } else {
            PointerWatch.shared.remove(self)
        }
    }

    func uniforms(size: SIMD2<Float>, scale: Float, look: SculptLook, time: Float = 0) -> SculptUniforms {
        var u = SculptUniforms()
        u.view = SIMD4(size.x, size.y, scale, time)
        u.span = SIMD4(0, 0, size.x, size.y)
        u.extra.w = look.shadow
        u.light = SculptUniforms.key()
        u.set(look)
        return u
    }
}

/// The wallpaper as a texture, for bodies of glass.
@MainActor
enum SculptWall {
    private static var made: (picture: CGImage, texture: MTLTexture)?

    static func texture(_ layer: DesktopBackdrop.Layer?) -> MTLTexture? {
        guard let picture = layer?.picture else { return nil }
        if let made, made.picture === picture { return made.texture }
        guard let texture = SculptEngine.shared?.texture(picture, longest: 2560, mipmapped: true) else { return nil }
        made = (picture, texture)
        return texture
    }

    /// uv = xy + point · zw for a view that lies at `rect` on screen.
    static func mapping(_ layer: DesktopBackdrop.Layer?, rect: NSRect?) -> SIMD4<Float> {
        guard let frame = layer?.frame, let rect, frame.width > 0, frame.height > 0 else { return .zero }
        return SIMD4(Float((rect.minX - frame.minX) / frame.width), Float((frame.maxY - rect.maxY) / frame.height),
                     Float(1 / frame.width), Float(1 / frame.height))
    }
}

extension RGBA {
    var simd: SIMD3<Float> { SIMD3(Float(r), Float(g), Float(b)) }
}
