import CoreGraphics
import Foundation
import Metal
import simd

/// Matches `A` in the shader: one pet, ball, heart or firefly.
struct PenActor {
    /// 0 to 4 are the pets, in the order of `PetKind`.
    enum Shape: Float { case cat, dog, bunny, chick, claude, ball = 10, heart = 11, zee = 12, firefly = 20 }

    var at = SIMD4<Float>(), pose = SIMD4<Float>(), head = SIMD4<Float>(), more = SIMD4<Float>(0, 1, 0, 1)
    var fur = SIMD4<Float>(), belly = SIMD4<Float>(), accent = SIMD4<Float>(), eye = SIMD4<Float>()
    var box = SIMD4<Float>()

    init(_ shape: Shape, at p: SIMD3<Float>, heading: Float = 0, size: Float) {
        at = SIMD4(p, heading)
        pose.x = shape.rawValue
        more.y = size
    }

    var isLight: Bool { pose.x == Shape.firefly.rawValue }

    /// Where on screen it and its shadow can be.
    mutating func measure(_ camera: StageCamera, key: SIMD3<Float>) {
        let k = more.y, pet = pose.x < 10
        let mid = SIMD3(at.x, at.y + (pet ? 0.36 * k : 0), at.z), reach = pet ? 0.54 * k : isLight ? k : 1.35 * k
        let c = camera.project(mid), r = CGFloat(reach * camera.scale) * c.zoom + 1.5
        var rect = CGRect(x: c.point.x - r, y: c.point.y - r, width: r * 2, height: r * 2)
        if pose.x <= 10 {
            // Its shadow falls away from the light, onto the lawn.
            let long = (mid.y + reach * 0.5) / key.y
            let end = camera.project(SIMD3(mid.x - key.x * long, 0, mid.z - key.z * long)).point
            rect = rect.union(CGRect(x: end.x - r * 0.7, y: end.y - r * 0.6, width: r * 1.4, height: r * 1.2))
        }
        box = SIMD4(Float(rect.minX), Float(rect.minY), Float(rect.width), Float(rect.height))
    }
}

/// The lie of the land for a widget's size.
struct PenPlan: Equatable {
    let size: CGSize
    let margin: CGFloat
    let half: SIMD2<Float>
    let camera: StageCamera
    let thickness: Float = 0.20
    /// Middle and size.
    let house: SIMD3<Float>, tree: SIMD3<Float>
    let bed: SIMD2<Float>?, bowls: SIMD2<Float>, lantern: SIMD3<Float>, pad: SIMD2<Float>
    let petSize: Float
    static let nowhere: Float = 99

    /// One pet from close by, on a patch of lawn: for the Dock.
    init(portrait side: CGFloat) {
        size = CGSize(width: side, height: side)
        margin = 0
        half = SIMD2(2.4, 2.4)
        var c = StageCamera()
        c.tilt = 1.02
        c.distance = 9
        c.target = SIMD3(0, 0.36, 0)
        c.scale = Float(side) / 0.80
        c.center = SIMD2(Float(side / 2), Float(side * 0.53))
        camera = c
        house = .zero; tree = .zero
        bed = nil
        bowls = SIMD2(repeating: Self.nowhere); pad = bowls
        lantern = SIMD3(1.9, -1.9, 0.5)
        petSize = 1
    }

    init(size: CGSize, margin: CGFloat) {
        self.size = size
        self.margin = margin
        let wide = size.width > size.height * 1.4
        var c = StageCamera()
        c.tilt = 0.80
        c.distance = 13
        c.scale = Float(size.width) / (wide ? 4.22 : 2.30)
        half = wide ? SIMD2(2.06, 1.02) : SIMD2(1.10, 1.10)
        house = wide ? SIMD3(-1.42, -0.46, 0.82) : SIMD3(-0.54, -0.60, 0.70)
        tree = wide ? SIMD3(1.52, -0.50, 0.92) : SIMD3(0.68, -0.68, 0.74)
        bed = wide ? SIMD2(-0.50, -0.52) : nil
        bowls = wide ? SIMD2(0.72, -0.60) : SIMD2(0.70, 0.02)
        lantern = wide ? SIMD3(-0.93, -0.72, 0.52) : SIMD3(-0.06, -0.86, 0.46)
        pad = wide ? SIMD2(1.62, 0.42) : SIMD2(-0.72, 0.68)
        petSize = wide ? 0.95 : 0.84
        c.center = SIMD2(Float(margin + size.width / 2), Float(margin + size.height / 2))
        // The block reaches the lower edge; the tree and the roof stand into the room above.
        let low = c.project(SIMD3(0, -thickness, half.y)).point.y
        c.center.y += Float(margin + size.height - 3 - low)
        camera = c
    }
}

/// The hour of the day, as light.
struct PenLight: Equatable {
    var night: Float
    var dusk: Float

    /// Night from ten to six, a warm hour on both sides, in steps so the world is redrawn seldom.
    init(hour: Double) {
        func ramp(_ from: Double, _ to: Double) -> Float { Float(min(max((hour - from) / (to - from), 0), 1)) }
        let evening = ramp(20, 21.5), morning = 1 - ramp(5.5, 7)
        night = ((max(evening, morning) * 10).rounded()) / 10
        let warm = max(min(ramp(17.5, 19.5), 1 - ramp(20.5, 21.5)), min(ramp(5.5, 6.5), 1 - ramp(7, 8.5)))
        dusk = (warm * 10).rounded() / 10
    }

    init(night: Float, dusk: Float) { self.night = night; self.dusk = dusk }
}

/// Draws the pen: the world once, the pets on top of it for every frame.
///
/// The world takes the graphics chip up to half a second. In one go that would hold up the
/// whole screen, so it is drawn in thin strips away from the main thread, and the old one
/// stays until the new one is done.
final class PenScene: @unchecked Sendable {
    static let passes: [(name: String, vertex: String, format: MTLPixelFormat)] = [
        ("worldFragment", "stageVertex", SculptEngine.format), ("depthFragment", "stageVertex", .rg32Float),
        ("backFragment", "stageVertex", SculptEngine.format), ("petFragment", "petVertex", SculptEngine.format),
        ("glowFragment", "petVertex", SculptEngine.format)
    ]

    private struct StageKey: Equatable {
        var plan: PenPlan, light: PenLight, pad: Bool, scale: Float
        var width: Int { Int((Float(plan.size.width + plan.margin * 2) * scale).rounded()) }
        var height: Int { Int((Float(plan.size.height + plan.margin * 2) * scale).rounded()) }
        /// The same picture at another hour.
        func isLike(_ other: StageKey) -> Bool { plan == other.plan && scale == other.scale }
    }

    private struct World { var key: StageKey, color: MTLTexture, depth: MTLTexture }

    private static let maker = DispatchQueue(label: "app.tact.sculpt.pen", qos: .utility)
    private static let commands = SculptEngine.shared?.device.makeCommandQueue()

    private let lock = NSLock()
    private var world: World?
    private var wanted: StageKey?
    /// A new world is there and wants to be shown.
    var onWorld: (@MainActor () -> Void)?

    /// Draws a world strip by strip, a few milliseconds each. Never on the main thread of the app.
    private static func make(_ key: StageKey) -> World? {
        guard let engine = StageEngine.load(.pen), let device = SculptEngine.shared?.device, let commands else { return nil }
        func texture(_ format: MTLPixelFormat) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: key.width, height: key.height, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            return device.makeTexture(descriptor: d)
        }
        guard key.width > 0, key.height > 0, let color = texture(SculptEngine.format), let depth = texture(.rg32Float) else { return nil }
        var u = uniforms(key.plan, key.light, pad: key.pad, scale: key.scale)
        let rows = max(2, 3200 / key.width * (key.scale > 1.5 ? 2 : 1))
        for (name, target, high) in [("worldFragment", color, rows), ("depthFragment", depth, rows * 8)] {
            guard let state = engine[name] else { return nil }
            var top = 0
            while top < key.height {
                let pass = MTLRenderPassDescriptor.onto(target)
                if top > 0 { pass.colorAttachments[0].loadAction = .load }
                guard let buffer = commands.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
                encoder.setRenderPipelineState(state)
                encoder.setScissorRect(MTLScissorRect(x: 0, y: top, width: key.width, height: min(high, key.height - top)))
                encoder.setVertexBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
                encoder.setFragmentBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                encoder.endEncoding()
                buffer.commit()
                buffer.waitUntilCompleted()
                top += high
            }
        }
        return World(key: key, color: color, depth: depth)
    }

    /// The world for `key`, or the last one of the same size while the new one is being drawn.
    private func current(_ key: StageKey, wait: Bool) -> World? {
        if let world = lock.withLock({ world }), world.key == key { return world }
        if wait {
            let made = Self.make(key)
            lock.withLock { world = made }
            return made
        }
        let ask = lock.withLock { () -> Bool in
            defer { wanted = key }
            return wanted != key
        }
        if ask {
            Self.maker.async { [weak self] in
                // Only the newest wish counts.
                guard let self, self.lock.withLock({ self.wanted == key }), let made = Self.make(key) else { return }
                self.lock.withLock { self.world = made }
                DispatchQueue.main.async { MainActor.assumeIsolated { self.onWorld?() } }
            }
        }
        return lock.withLock { world.flatMap { $0.key.isLike(key) ? $0 : nil } }
    }

    static func key(_ light: PenLight) -> SIMD3<Float> { simd_normalize(SIMD3(-0.58, 0.80, 0.10)) }

    static func uniforms(_ plan: PenPlan, _ light: PenLight, pad: Bool, scale: Float) -> StageUniforms {
        var u = StageUniforms()
        u.view = SIMD4(Float(plan.size.width + plan.margin * 2), Float(plan.size.height + plan.margin * 2), scale, 0)
        plan.camera.apply(to: &u)
        u.key = SIMD4(key(light), 1)
        // Blades about two and a half pixels wide.
        u.a = SIMD4(light.night, light.dusk, scale > 1.5 ? 8 : 16, min(plan.camera.scale * max(scale, 1.4) / 2.6, 62))
        u.b = SIMD4(plan.half.x, plan.half.y, plan.thickness, 0)
        u.c = SIMD4(plan.house, 0)
        u.d = SIMD4(plan.tree, 0)
        let bed = plan.bed ?? SIMD2(repeating: PenPlan.nowhere)
        u.e = SIMD4(bed.x, bed.y, plan.bowls.x, plan.bowls.y)
        u.f = SIMD4(plan.pad.x, plan.pad.y, pad ? 1 : 0, 0)
        u.g = SIMD4(plan.lantern, 0)
        return u
    }

    func subject(_ plan: PenPlan, _ light: PenLight, pad: Bool, actors: [PenActor], scale: Float, wait: Bool = false) -> SculptEngine.Subject? {
        guard let engine = StageEngine.ready(.pen), let world = current(StageKey(plan: plan, light: light, pad: pad, scale: scale), wait: wait) else { return nil }
        let u = Self.uniforms(plan, light, pad: pad, scale: scale)
        let sun = Self.key(light)
        // From the back to the front.
        let actors = actors.sorted { $0.at.z < $1.at.z }.map { actor -> PenActor in
            var a = actor
            a.measure(plan.camera, key: sun)
            return a
        }
        return .stage { buffer, target in
            var u = u
            guard let back = engine["backFragment"], let pet = engine["petFragment"], let glow = engine["glowFragment"],
                  let encoder = buffer.makeRenderCommandEncoder(descriptor: .onto(target)) else { return }
            encoder.setVertexBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.setRenderPipelineState(back)
            encoder.setFragmentTexture(world.color, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.setFragmentTexture(world.depth, index: 0)
            for var actor in actors {
                encoder.setRenderPipelineState(actor.isLight ? glow : pet)
                encoder.setVertexBytes(&actor, length: MemoryLayout<PenActor>.stride, index: 1)
                encoder.setFragmentBytes(&actor, length: MemoryLayout<PenActor>.stride, index: 1)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
            encoder.endEncoding()
        }
    }
}
