import SwiftUI
import AppKit

// Surfaces after stole.cc: printed paper with grain, brushed metal, the rainbow of a CD,
// a backlit LCD and a slowly moving color field.

/// Film grain, drawn once and tiled.
@MainActor
enum GrainTexture {
    static let image: NSImage = {
        let size = 160
        var pixels = [UInt8](repeating: 0, count: size * size)
        var seed: UInt32 = 0x9E3779B9
        for i in pixels.indices {
            seed ^= seed << 13
            seed ^= seed >> 17
            seed ^= seed << 5
            pixels[i] = UInt8(truncatingIfNeeded: seed >> 24)
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let cg = CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: size,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
        return NSImage(cgImage: cg, size: NSSize(width: size / 2, height: size / 2))
    }()
}

struct GrainLayer: View {
    let amount: Double
    var dark = false

    var body: some View {
        if amount > 0 {
            Image(nsImage: GrainTexture.image)
                .resizable(resizingMode: .tile)
                .opacity(min(amount * 2.2, 0.7))
                .blendMode(dark ? .screen : .multiply)
                .allowsHitTesting(false)
        }
    }
}

extension RGBA {
    /// Lighter (positive) or darker (negative) by `amount` (0…1).
    func shifted(_ amount: Double) -> RGBA {
        let target = amount > 0 ? 1.0 : 0.0
        let t = abs(amount)
        return RGBA(r + (target - r) * t, g + (target - g) * t, b + (target - b) * t, a)
    }
}

/// Paper: flat color, grain and a soft sheen from the top.
struct PaperMaterial: View {
    let color: RGBA
    let grain: Double

    var body: some View {
        let dark = color.luminance < 0.3
        ZStack {
            Rectangle().fill(color.color)
            LinearGradient(
                colors: [Color.white.opacity(dark ? 0.06 : 0.22), Color.clear],
                startPoint: .top, endPoint: .center
            )
            GrainLayer(amount: grain > 0 ? grain : 0.08, dark: dark)
        }
    }
}

/// Brushed metal: three-tone gradient with fine horizontal streaks.
struct MetalMaterial: View {
    let color: RGBA
    let grain: Double

    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: color.shifted(0.45).color, location: 0),
                    .init(color: color.shifted(0.1).color, location: 0.45),
                    .init(color: color.shifted(-0.18).color, location: 0.55),
                    .init(color: color.shifted(0.05).color, location: 1)
                ],
                startPoint: .top, endPoint: .bottom
            )
            Canvas { context, size in
                var y: CGFloat = 0
                var i = 0
                while y < size.height {
                    let alpha = 0.035 + 0.03 * Double((i * 7919) % 5) / 4
                    context.fill(
                        Path(CGRect(x: 0, y: y, width: size.width, height: 0.6)),
                        with: .color(.white.opacity(alpha))
                    )
                    y += 1.4
                    i += 1
                }
            }
            .blendMode(.overlay)
            GrainLayer(amount: grain, dark: color.luminance < 0.3)
        }
    }
}

/// The rainbow sheen of a CD, with a glassy highlight.
struct HoloMaterial: View {
    let grain: Double

    var body: some View {
        ZStack {
            Rectangle().fill(Color(white: 0.93))
            AngularGradient(
                colors: [
                    Color(red: 1.0, green: 0.78, blue: 0.86), Color(red: 1.0, green: 0.93, blue: 0.7),
                    Color(red: 0.74, green: 1.0, blue: 0.84), Color(red: 0.7, green: 0.9, blue: 1.0),
                    Color(red: 0.84, green: 0.76, blue: 1.0), Color(red: 1.0, green: 0.78, blue: 0.86)
                ],
                center: UnitPoint(x: 0.3, y: 1.6)
            )
            .opacity(0.85)
            LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0)], startPoint: .top, endPoint: .center)
            GrainLayer(amount: grain)
        }
    }
}

/// A backlit LCD: pale glass, a fine dot grid and a glow at the edges.
struct LCDMaterial: View {
    let color: RGBA

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [color.shifted(0.25).color, color.color, color.shifted(-0.25).color],
                center: .center, startRadius: 0, endRadius: 260
            )
            Canvas { context, size in
                let step: CGFloat = 3
                var y: CGFloat = 1
                while y < size.height {
                    var x: CGFloat = 1
                    while x < size.width {
                        context.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(.black.opacity(0.07)))
                        x += step
                    }
                    y += step
                }
            }
            LinearGradient(colors: [Color.white.opacity(0.25), Color.clear], startPoint: .top, endPoint: .center)
        }
    }
}

/// A color field that drifts slowly between the two gradient colors and the spot color.
struct LiveMaterial: View {
    let start: RGBA
    let end: RGBA
    let spot: RGBA?
    let grain: Double
    @Environment(\.tactPreview) private var preview
    @ObservedObject private var power = PowerState.shared

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: preview || power.reduced)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                if #available(macOS 15.0, *) {
                    mesh(t)
                } else {
                    fallback(t)
                }
                GrainLayer(amount: grain, dark: true)
            }
        }
    }

    @available(macOS 15.0, *)
    private func mesh(_ t: Double) -> some View {
        let a = Float(sin(t * 0.35) * 0.18)
        let b = Float(cos(t * 0.27) * 0.2)
        let middle = spot.map { $0.shifted(-0.3).color } ?? start.shifted(0.2).color
        return MeshGradient(
            width: 3, height: 2,
            points: [
                [0, 0], [0.5 + a, 0], [1, 0],
                [0, 1], [0.5 + b, 1], [1, 1]
            ],
            colors: [
                start.color, middle, end.color,
                end.shifted(-0.2).color, start.shifted(-0.1).color, middle
            ]
        )
    }

    private func fallback(_ t: Double) -> some View {
        let angle = Angle.degrees(t * 12)
        return AngularGradient(colors: [start.color, end.color, spot?.color ?? start.color, start.color], center: .center, angle: angle)
            .blur(radius: 20)
    }
}
