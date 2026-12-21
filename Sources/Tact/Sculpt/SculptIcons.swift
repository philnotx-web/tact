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

    /// The icon turned; about two milliseconds.
    func picture(_ body: Body, yaw: Float, pitch: Float) -> CGImage? {
        Self.draw(body.field, body.art, body.halfExtent, body.top, turn: sculptTurn(yaw: yaw, pitch: pitch))
    }

    nonisolated private static func draw(_ field: MTLTexture, _ art: MTLTexture, _ half: SIMD2<Float>, _ top: Float, turn: simd_float3x3) -> CGImage? {
        let side: Float = 100
        var u = SculptUniforms()
        u.view = SIMD4(side, side, Float(pixels) / side, 0)
        u.span = SIMD4(0, 0, side, side)
        u.light = SculptUniforms.key()
        u.set(SculptLook(material: .porcelain, roughness: 0.14))
        u.extra.w = 1
        let piece = SculptPiece(field: field, halfExtent: half, top: top, center: SIMD2(side / 2, side / 2), scale: side,
                                turn: turn, art: art, artAmount: 1)
        return SculptEngine.shared?.image(.pieces([piece]), u, width: pixels, height: pixels)
    }
}

/// A Dock icon as a body. Under the pointer it turns once, as if picked up; while its app
/// starts it spins.
struct SculptDockIcon: View {
    let image: NSImage
    let key: String
    let size: CGFloat
    var active = false
    var launching = false

    @ObservedObject private var icons = SculptIcons.shared
    @State private var frame: CGImage?
    @State private var turning: Task<Void, Never>?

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
        .onChange(of: active) { _, on in
            guard on, !launching, let body else { return }
            // Turns away, comes back past the middle and settles.
            play(body, seconds: 0.75) { t in
                let swing = sin(t * .pi * 2) * exp(-t * 2.6)
                return (Float(swing) * 0.85, Float(sin(t * .pi)) * -0.14)
            }
        }
        .onChange(of: launching) { _, on in
            guard on, let body else { return }
            play(body, seconds: 1.1) { t in
                let k = t * t * (3 - 2 * t)
                return (Float(k) * 2 * .pi, Float(sin(t * .pi)) * 0.12)
            }
        }
    }

    private func play(_ body: SculptIcons.Body, seconds: Double, _ pose: @escaping (Double) -> (Float, Float)) {
        turning?.cancel()
        turning = Task { @MainActor in
            let start = CACurrentMediaTime()
            while !Task.isCancelled {
                let t = (CACurrentMediaTime() - start) / seconds
                if t >= 1 { break }
                let (yaw, pitch) = pose(t)
                frame = icons.picture(body, yaw: yaw, pitch: pitch)
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
            if !Task.isCancelled { frame = nil }
        }
    }
}
