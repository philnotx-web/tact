import AppKit
import SwiftUI
import simd

/// Every app's own icon as a body: made once in the background, then kept as a picture,
/// with its relief at hand for when the icon turns.
@MainActor
final class SculptIcons: ObservableObject {
    static let shared = SculptIcons()

    struct Body: @unchecked Sendable {
        let field: MTLTexture
        let art: MTLTexture
        let halfExtent: SIMD2<Float>
        let top: Float
        let still: CGImage
    }

    @Published private var bodies: [String: Body] = [:]
    private var pending: Set<String> = []
    nonisolated static let pixels = 256

    /// The relief of an icon; nil until it is made (then the view updates).
    func body(for key: String, icon: NSImage) -> Body? {
        // The calendar shows another page each day.
        let id = key == "com.apple.iCal" ? key + "|\(Calendar.current.component(.day, from: Date()))" : key
        if let made = bodies[id] { return made }
        guard !pending.contains(id), let engine = SculptEngine.shared else { return nil }
        pending.insert(id)
        var rect = NSRect(x: 0, y: 0, width: 512, height: 512)
        guard let picture = icon.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        Task.detached(priority: .userInitiated) {
            guard let relief = SculptIcon.relief(of: picture),
                  let field = engine.texture(relief.field, fine: false), let art = engine.texture(relief.art),
                  let still = Self.draw(field, art, relief.field.halfExtent, relief.field.top, turn: matrix_identity_float3x3) else { return }
            let body = Body(field: field, art: art, halfExtent: relief.field.halfExtent, top: relief.field.top, still: still)
            await MainActor.run { self.bodies[id] = body }
        }
        return nil
    }

    /// The icon turned. Drawn while the main thread goes on: a busy graphics chip may
    /// drop frames of this icon, but never holds up the Dock.
    func picture(_ body: Body, _ pose: IconPose) async -> CGImage? {
        let (piece, u) = Self.scene(body.field, body.art, body.halfExtent, body.top,
                                    turn: sculptTurn(yaw: Float(pose.yaw), pitch: Float(pose.pitch), roll: Float(pose.roll)))
        return await SculptEngine.shared?.picture(.pieces([piece]), u, width: Self.pixels, height: Self.pixels)
    }

    nonisolated private static func draw(_ field: MTLTexture, _ art: MTLTexture, _ half: SIMD2<Float>, _ top: Float, turn: simd_float3x3) -> CGImage? {
        let (piece, u) = scene(field, art, half, top, turn: turn)
        return SculptEngine.shared?.image(.pieces([piece]), u, width: pixels, height: pixels)
    }

    nonisolated private static func scene(_ field: MTLTexture, _ art: MTLTexture, _ half: SIMD2<Float>, _ top: Float, turn: simd_float3x3) -> (SculptPiece, SculptUniforms) {
        let side: Float = 100
        var u = SculptUniforms()
        u.view = SIMD4(side, side, Float(pixels) / side, 0)
        u.span = SIMD4(0, 0, side, side)
        u.light = SculptUniforms.key()
        u.set(SculptLook(material: .porcelain, roughness: 0.14))
        u.extra.w = 1
        let piece = SculptPiece(field: field, halfExtent: half, top: top, center: SIMD2(side / 2, side / 2), scale: side,
                                turn: turn, art: art, artAmount: 1)
        return (piece, u)
    }
}

/// A Dock icon as a body. It moves under the pointer and while its app starts, in the
/// ways picked in Studio → Dock.
struct SculptDockIcon: View {
    let image: NSImage
    let key: String
    let size: CGFloat
    var active = false
    var launching = false

    /// What is under way. Not observed: only the finished frames redraw the icon.
    private final class Driver {
        var task: Task<Void, Never>?
        /// The pointer on the icon, -1…1 each way, and where the icon looks right now.
        var aim: SIMD2<Double>?
        var gaze = SIMD2<Double>.zero
    }

    @ObservedObject private var icons = SculptIcons.shared
    @State private var frame: CGImage?
    @State private var pose = IconPose()
    @State private var driver = Driver()

    private var settings: DockSettings { TactModel.shared.config.dock }

    var body: some View {
        let body = icons.body(for: key, icon: image)
        Group {
            if let picture = frame ?? body?.still {
                Image(decorative: picture, scale: 1).resizable().interpolation(.high)
            } else {
                Image(nsImage: image).resizable().interpolation(.high)
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(x: 1 + pose.squash * 0.6, y: 1 - pose.squash, anchor: .bottom)
        .offset(y: -pose.lift * size)
        .onContinuousHover { phase in
            guard let body, settings.hoverMotion == .tilt else { return }
            switch phase {
            case .active(let point):
                let at = SIMD2(point.x / size, point.y / size) * 2 - 1
                driver.aim = at.clamped(lowerBound: SIMD2(repeating: -1), upperBound: SIMD2(repeating: 1))
            case .ended:
                driver.aim = nil
            }
            follow(body)
        }
        .onChange(of: active) { _, on in
            guard let body else { return }
            let motion = settings.hoverMotion
            if on {
                if !launching, motion != .tilt || driver.aim == nil { play(motion, body) }
            } else if motion == .tilt {
                driver.aim = nil
                follow(body)
            }
        }
        .onChange(of: launching) { _, on in
            guard on, let body else { return }
            play(settings.launchMotion, body)
        }
        .onDisappear {
            driver.task?.cancel()
        }
    }

    /// Plays a motion once, from rest to rest.
    private func play(_ motion: IconMotion, _ body: SculptIcons.Body) {
        guard motion != .off else { return }
        driver.task?.cancel()
        driver.gaze = .zero
        driver.task = Task { @MainActor in
            let start = CACurrentMediaTime()
            while !Task.isCancelled {
                let now = CACurrentMediaTime(), t = (now - start) / motion.seconds
                // The pointer arrived while the icon was looking around by itself.
                if t >= 1 || (motion == .tilt && driver.aim != nil) { break }
                await show(motion.pose(t), body)
                await pause(since: now)
            }
            guard !Task.isCancelled else { return }
            driver.task = nil
            rest()
            if driver.aim != nil { follow(body) }
        }
    }

    /// Looks after the pointer, gliding, and back to the front when it has left.
    private func follow(_ body: SculptIcons.Body) {
        guard driver.task == nil else { return }
        driver.task = Task { @MainActor in
            var last = CACurrentMediaTime()
            while !Task.isCancelled {
                let now = CACurrentMediaTime(), aim = driver.aim ?? .zero
                driver.gaze += (aim - driver.gaze) * (1 - exp(-min(now - last, 0.1) * 11))
                last = now
                let left = aim - driver.gaze
                if abs(left.x) + abs(left.y) < 0.01 { break }
                await show(IconPose(yaw: driver.gaze.x * 0.55, pitch: driver.gaze.y * 0.45), body)
                await pause(since: now)
            }
            guard !Task.isCancelled else { return }
            driver.task = nil
            if driver.aim == nil {
                driver.gaze = .zero
                rest()
            }
        }
    }

    private func show(_ next: IconPose, _ body: SculptIcons.Body) async {
        guard let picture = await icons.picture(body, next), !Task.isCancelled else { return }
        frame = picture
        pose = next
    }

    /// Until the next frame is due, at best 120 times a second.
    private func pause(since start: Double) async {
        let left = 1 / 120 - (CACurrentMediaTime() - start)
        if left > 0.001 { try? await Task.sleep(nanoseconds: UInt64(left * 1e9)) } else { await Task.yield() }
    }

    private func rest() {
        frame = nil
        pose = IconPose()
    }
}
