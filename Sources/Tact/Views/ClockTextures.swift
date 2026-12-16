import SwiftUI
import AppKit
import QuartzCore
import CoreImage

// MARK: - Clock textures
//
// Living textures inside the digits of the clock: fire, embers, water, aurora, a sheen
// that passes over, glitter and snow. They are drawn by Core Animation in a layer the
// digits cut out, so the clock itself never redraws for them.

enum ClockTexture: String, Codable, CaseIterable, Identifiable {
    case none, fire, embers, water, aurora, sheen, glitter, snow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .fire: return "Fire"
        case .embers: return "Embers"
        case .water: return "Water"
        case .aurora: return "Aurora"
        case .sheen: return "Sheen"
        case .glitter: return "Glitter"
        case .snow: return "Snow"
        }
    }

    var symbol: String {
        switch self {
        case .none: return "circle.slash"
        case .fire: return "flame.fill"
        case .embers: return "fireplace.fill"
        case .water: return "drop.fill"
        case .aurora: return "rainbow"
        case .sheen: return "rectangle.portrait.and.arrow.right"
        case .glitter: return "sparkles"
        case .snow: return "snowflake"
        }
    }

    var blurb: String {
        switch self {
        case .none: return "The digits keep their colour."
        case .fire: return "Flames lick up through the digits."
        case .embers: return "Glowing coals with sparks rising."
        case .water: return "The digits fill with slow water and rising bubbles."
        case .aurora: return "Northern lights drift through the digits."
        case .sheen: return "A soft light passes over the digits now and then."
        case .glitter: return "Fine sparkles that glint and fade."
        case .snow: return "Flakes fall inside the digits."
        }
    }

    /// Textures that lie over the colour you chose instead of replacing it.
    var isOverlay: Bool { self == .sheen || self == .glitter || self == .snow }

    /// The light the texture casts around the digits.
    var glow: Color {
        switch self {
        case .fire: return Color(red: 1, green: 0.55, blue: 0.18)
        case .embers: return Color(red: 1, green: 0.38, blue: 0.1)
        case .water: return Color(red: 0.25, green: 0.65, blue: 1)
        case .aurora: return Color(red: 0.3, green: 0.95, blue: 0.75)
        default: return Color.white
        }
    }
}

/// The texture, sized to the clock; the clock masks it with its digits.
struct ClockTextureLayer: NSViewRepresentable {
    let texture: ClockTexture
    let speed: Double
    /// Still while Tact saves power.
    let animated: Bool

    func makeNSView(context: Context) -> ClockTextureView { ClockTextureView() }

    func updateNSView(_ view: ClockTextureView, context: Context) {
        view.show(texture, speed: speed, animated: animated)
    }
}

final class ClockTextureView: NSView {
    private var texture: ClockTexture = .none
    private var speed = 0.5
    private var key = ""

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ texture: ClockTexture, speed: Double, animated: Bool) {
        self.texture = texture
        self.speed = speed
        rebuild()
        // Holding the layer's clock freezes every animation in it where it is.
        if let root = layer {
            let paused = root.speed == 0
            if animated && paused {
                let pausedAt = root.timeOffset
                root.speed = 1
                root.timeOffset = 0
                root.beginTime = 0
                root.beginTime = root.convertTime(CACurrentMediaTime(), from: nil) - pausedAt
            } else if !animated && !paused {
                root.timeOffset = root.convertTime(CACurrentMediaTime(), from: nil)
                root.speed = 0
            }
        }
    }

    override func layout() {
        super.layout()
        rebuild()
    }

    private func rebuild() {
        guard let root = layer, bounds.width > 4, bounds.height > 4 else { return }
        let newKey = "\(texture.rawValue)|\(speed)|\(Int(bounds.width))x\(Int(bounds.height))"
        guard newKey != key else { return }
        key = newKey
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        let host = CALayer()
        host.frame = bounds
        root.addSublayer(host)
        let pace = 0.45 + 1.3 * speed
        switch texture {
        case .none: break
        case .fire: ClockTextures.fire(host, pace)
        case .embers: ClockTextures.embers(host, pace)
        case .water: ClockTextures.water(host, pace)
        case .aurora: ClockTextures.aurora(host, pace)
        case .sheen: ClockTextures.sheen(host, pace)
        case .glitter: ClockTextures.glitter(host, pace)
        case .snow: ClockTextures.snow(host, pace)
        }
        CATransaction.commit()
    }
}

enum ClockTextures {
    private typealias FX = AmbienceEffects

    private static func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// A vertical gradient over the whole host, bottom colour first.
    private static func base(_ host: CALayer, _ colors: [NSColor], _ locations: [NSNumber]? = nil) {
        let layer = CAGradientLayer()
        layer.frame = host.bounds
        layer.colors = colors.map(\.cgColor)
        layer.locations = locations
        layer.startPoint = CGPoint(x: 0.5, y: 0)
        layer.endPoint = CGPoint(x: 0.5, y: 1)
        host.addSublayer(layer)
    }

    /// The band where the digits are: the clock leaves some room around them.
    private static func digits(_ host: CALayer) -> CGRect {
        host.bounds.insetBy(dx: 0, dy: host.bounds.height * 0.12)
    }

    // MARK: Turbulence

    /// Smooth noise that tiles seamlessly, white with the noise in its alpha. `ridged` folds it
    /// into thin bright lines (caustics, cracks); `contrast` pushes it towards hard light and dark.
    static func turbulence(seed: UInt64, side: Int = 128, cells: Int = 4, octaves: Int = 4,
                           ridged: Bool = false, contrast: CGFloat = 1.6, floor: CGFloat = 0, sharpness: CGFloat = 1) -> CGImage {
        var dice = AmbienceEffects.Dice(seed)
        var grids: [[CGFloat]] = []
        for octave in 0..<octaves {
            let n = cells << octave
            grids.append((0..<(n * n)).map { _ in dice.next() })
        }
        var values = [CGFloat](repeating: 0, count: side * side)
        var low = CGFloat.greatestFiniteMagnitude, high = -CGFloat.greatestFiniteMagnitude
        for y in 0..<side {
            for x in 0..<side {
                var sum: CGFloat = 0, weight: CGFloat = 0, amplitude: CGFloat = 1
                for octave in 0..<octaves {
                    let n = cells << octave
                    let fx = CGFloat(x) / CGFloat(side) * CGFloat(n), fy = CGFloat(y) / CGFloat(side) * CGFloat(n)
                    let x0 = Int(fx) % n, y0 = Int(fy) % n
                    let x1 = (x0 + 1) % n, y1 = (y0 + 1) % n
                    var tx = fx - CGFloat(Int(fx)), ty = fy - CGFloat(Int(fy))
                    tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
                    let g = grids[octave]
                    let top = g[y0 * n + x0] * (1 - tx) + g[y0 * n + x1] * tx
                    let bottom = g[y1 * n + x0] * (1 - tx) + g[y1 * n + x1] * tx
                    sum += (top * (1 - ty) + bottom * ty) * amplitude
                    weight += amplitude
                    amplitude *= 0.5
                }
                let v = sum / weight
                values[y * side + x] = v
                low = min(low, v); high = max(high, v)
            }
        }
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        for i in 0..<(side * side) {
            var v = (values[i] - low) / max(high - low, 0.0001)
            // Ridged: bright where the noise crosses its middle, a web of lines like cracks or caustics.
            if ridged { v = 1 - abs(v * 2 - 1) }
            v = max(0, min(1, (v - 0.5) * contrast + 0.5))
            v = max(0, (v - floor) / (1 - floor))
            v = v * v * (3 - 2 * v)
            // Raised to a power, only the crests stay bright: thin lines instead of patches.
            if sharpness != 1 { v = pow(v, sharpness) }
            let a = UInt8(v * 255)
            bytes[i * 4] = a; bytes[i * 4 + 1] = a; bytes[i * 4 + 2] = a; bytes[i * 4 + 3] = a
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    private static let smoke = turbulence(seed: 0x5310, cells: 3, contrast: 1.5)
    private static let licks = turbulence(seed: 0xF1A3, cells: 4, contrast: 2.2, floor: 0.15)
    private static let cracks = turbulence(seed: 0xC4AC, cells: 4, octaves: 3, ridged: true, contrast: 1.2, sharpness: 6)
    private static let caustics = turbulence(seed: 0xCA05, cells: 4, octaves: 3, ridged: true, contrast: 1.3, floor: 0.1, sharpness: 3)
    private static let curtains = turbulence(seed: 0xA4C1, cells: 5, octaves: 3, contrast: 1.8, floor: 0.1)

    /// `color` seen through moving noise: the noise is laid in tiles of `tile` and slides by one tile
    /// along `direction` every `seconds`, so it flows forever without a seam. `fade` lets it fade
    /// from the bottom (first value) to the top (last value).
    private static func flow(_ parent: CALayer, frame: CGRect, color: NSColor, noise: CGImage, tile: CGSize,
                             direction: CGVector, seconds: Double, fade: [CGFloat]? = nil, opacity: Float = 1, rate: Float = 30) {
        let container = CALayer()
        container.frame = frame
        container.opacity = opacity
        if let fade {
            let mask = CAGradientLayer()
            mask.frame = container.bounds
            mask.colors = fade.map { NSColor.white.withAlphaComponent($0).cgColor }
            mask.startPoint = CGPoint(x: 0.5, y: 0)
            mask.endPoint = CGPoint(x: 0.5, y: 1)
            container.mask = mask
        }
        let fill = CALayer()
        fill.frame = container.bounds
        fill.backgroundColor = color.cgColor
        let sheet = CALayer()
        let cols = Int(ceil(frame.width / tile.width)) + 2, rows = Int(ceil(frame.height / tile.height)) + 2
        sheet.frame = CGRect(x: -tile.width, y: -tile.height, width: CGFloat(cols) * tile.width, height: CGFloat(rows) * tile.height)
        for row in 0..<rows {
            for col in 0..<cols {
                let piece = CALayer()
                piece.contents = noise
                piece.frame = CGRect(x: CGFloat(col) * tile.width, y: CGFloat(row) * tile.height, width: tile.width, height: tile.height)
                sheet.addSublayer(piece)
            }
        }
        let slide = CABasicAnimation(keyPath: "position")
        slide.fromValue = NSValue(point: sheet.position)
        slide.toValue = NSValue(point: CGPoint(x: sheet.position.x + direction.dx * tile.width, y: sheet.position.y + direction.dy * tile.height))
        slide.duration = seconds
        slide.repeatCount = .infinity
        AmbienceEffects.pace(slide, rate)
        sheet.add(slide, forKey: "flow")
        fill.mask = sheet
        container.addSublayer(fill)
        parent.addSublayer(container)
    }

    /// A tongue of flame: wide and hot at the root, a ragged wavering tip, the edge burnt soft.
    private static func tongue(seed: UInt64) -> CGImage {
        let width = 72, height = 160
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var dice = AmbienceEffects.Dice(seed)
        let w = CGFloat(width), h = CGFloat(height)
        let lean = dice.range(-0.14, 0.14) * w
        let path = CGMutablePath()
        path.move(to: CGPoint(x: w * 0.5, y: h * 0.04))
        // Up the right side in ragged steps to the tip, and back down the left.
        let steps = 6
        for i in 1...steps {
            let k = CGFloat(i) / CGFloat(steps)
            let half = w * 0.36 * pow(1 - k, 0.8) * (1 + dice.range(-0.18, 0.18))
            path.addQuadCurve(to: CGPoint(x: w * 0.5 + lean * k * k + half, y: h * (0.06 + 0.88 * k)),
                              control: CGPoint(x: w * 0.5 + lean * k * k + half * 1.15 + dice.range(-3, 3), y: h * (0.06 + 0.88 * (k - 0.08))))
        }
        for i in stride(from: steps - 1, through: 0, by: -1) {
            let k = CGFloat(i) / CGFloat(steps)
            let half = w * 0.36 * pow(1 - k, 0.8) * (1 + dice.range(-0.18, 0.18))
            path.addQuadCurve(to: CGPoint(x: w * 0.5 + lean * k * k - half, y: h * (0.06 + 0.88 * k)),
                              control: CGPoint(x: w * 0.5 + lean * k * k - half * 1.15 + dice.range(-3, 3), y: h * (0.06 + 0.88 * (k + 0.08))))
        }
        path.closeSubpath()
        context.addPath(path)
        context.clip()
        let colors = [CGColor(srgbRed: 1, green: 0.97, blue: 0.85, alpha: 1), CGColor(srgbRed: 1, green: 0.78, blue: 0.3, alpha: 0.95),
                      CGColor(srgbRed: 1, green: 0.42, blue: 0.08, alpha: 0.7), CGColor(srgbRed: 0.85, green: 0.15, blue: 0.02, alpha: 0)] as CFArray
        let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.22, 0.6, 1])!
        context.drawRadialGradient(gradient, startCenter: CGPoint(x: w * 0.5, y: h * 0.12), startRadius: 0,
                                   endCenter: CGPoint(x: w * 0.5 + lean * 0.4, y: h * 0.3), endRadius: h * 0.75, options: [])
        let sharp = CIImage(cgImage: context.makeImage()!)
        let soft = sharp.clampedToExtent().applyingGaussianBlur(sigma: 3.2).cropped(to: sharp.extent)
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(soft, from: sharp.extent) ?? context.makeImage()!
    }

    private static let tongues: [CGImage] = (0..<5).map { tongue(seed: 0x70E0 + UInt64($0) * 7919) }

    // MARK: Textures

    static func fire(_ host: CALayer, _ pace: Double) {
        let w = host.bounds.width
        let band = digits(host)
        // Embers dark at the top, the heat bright at the root, the colours running into each other.
        base(host, [rgb(0xFFB24A), rgb(0xF0601A), rgb(0xA8240A), rgb(0x521004), rgb(0x1E0502)], [0, 0.18, 0.42, 0.7, 1])
        // Heat rising: bright licks flowing up through the lower half...
        flow(host, frame: host.bounds, color: rgb(0xFFD27A), noise: licks,
             tile: CGSize(width: band.height * 0.55, height: band.height * 1.1), direction: CGVector(dx: 0, dy: 1),
             seconds: 1.6 / pace, fade: [1, 0.85, 0.3, 0])
        // ...and dark smoke drifting slower through the top, for depth.
        flow(host, frame: host.bounds, color: rgb(0x260602), noise: smoke,
             tile: CGSize(width: band.height * 0.9, height: band.height * 1.4), direction: CGVector(dx: 0.15, dy: 1),
             seconds: 3.4 / pace, fade: [0, 0.1, 0.55, 0.8])
        // Tongues of flame, one after another: big ones behind, small hot ones in front.
        var dice = FX.Dice(0xF12E)
        let rows: [(CGFloat, CGFloat, CGFloat, Float)] = [
            // size (share of the band), height reached, density, peak
            (0.62, 1.15, 0.1, 0.8),
            (0.42, 0.85, 0.07, 0.95),
        ]
        for (sizeK, topK, density, peak) in rows {
            let count = max(8, Int(w / (band.height * density)))
            for index in 0..<count {
                let size = band.height * sizeK * dice.range(0.75, 1.25)
                let x = (CGFloat(index) + dice.next()) / CGFloat(count) * w
                let top = band.minY + band.height * topK * dice.range(0.7, 1.1)
                let sway = dice.range(-0.1, 0.1) * size
                let points = [CGPoint(x: x, y: band.minY - size * 0.25),
                              CGPoint(x: x + sway, y: band.minY + (top - band.minY) * 0.45),
                              CGPoint(x: x - sway * 0.6, y: top)]
                let duration = Double(dice.range(0.9, 1.6)) / pace
                FX.drifter(in: host, image: tongues[index % tongues.count], size: size * 0.55, points: points, duration: duration,
                           alpha: [0, peak, peak * 0.8, 0], alphaTimes: [0, 0.12, 0.6, 1], scale: (1, 0.55),
                           offset: duration * Double(dice.next()), aspect: 2.2)
            }
        }
        // The light of a fire never holds still.
        let flicker = CALayer()
        flicker.frame = host.bounds
        flicker.backgroundColor = rgb(0xFFE6A8, 0.12).cgColor
        let beat = CAKeyframeAnimation(keyPath: "opacity")
        beat.values = [0, 0.8, 0.2, 1, 0.1, 0.6, 0]
        beat.duration = 1.3 / pace
        beat.repeatCount = .infinity
        FX.pace(beat, 15)
        flicker.add(beat, forKey: "flicker")
        host.addSublayer(flicker)
    }

    static func embers(_ host: CALayer, _ pace: Double) {
        let w = host.bounds.width
        let band = digits(host)
        // Charcoal, darkest at the top.
        base(host, [rgb(0x6A1A08), rgb(0x3A0C05), rgb(0x1E0603), rgb(0x120302)], [0, 0.3, 0.65, 1])
        // Glowing cracks wandering slowly through the coal.
        flow(host, frame: host.bounds, color: rgb(0xFF6A1A), noise: cracks,
             tile: CGSize(width: band.height * 0.8, height: band.height * 0.8), direction: CGVector(dx: 1, dy: 0.3),
             seconds: 14 / pace, fade: [1, 0.9, 0.6, 0.35], rate: 20)
        flow(host, frame: host.bounds, color: rgb(0xFFC060), noise: cracks,
             tile: CGSize(width: band.height * 0.55, height: band.height * 0.55), direction: CGVector(dx: -1, dy: 0.2),
             seconds: 11 / pace, fade: [0.8, 0.5, 0.15, 0], opacity: 0.7, rate: 20)
        // Heat breathing through it all.
        var dice = FX.Dice(0xE4B2)
        let coal = FX.speck(rgb(0xFF7A22), core: 0.1)
        for _ in 0..<max(5, Int(w / (band.height * 0.3))) {
            let size = band.height * dice.range(0.35, 0.6)
            let glow = CALayer()
            glow.contents = coal
            glow.bounds = CGRect(x: 0, y: 0, width: size * 1.4, height: size)
            glow.position = CGPoint(x: dice.next() * w, y: band.minY + band.height * dice.range(0, 0.4))
            glow.opacity = 0.2
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.04
            breathe.toValue = 0.3
            breathe.duration = Double(dice.range(1.4, 2.8)) / pace
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timeOffset = breathe.duration * Double(dice.next())
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            FX.pace(breathe, 15)
            glow.add(breathe, forKey: "breathe")
            host.addSublayer(glow)
        }
        // Sparks rising through the digits.
        let spark = FX.speck(rgb(0xFFD58A), core: 0.3)
        for _ in 0..<max(14, Int(w / (band.height * 0.05))) {
            let size = band.height * dice.range(0.025, 0.06)
            let x = dice.next() * w
            let lean = dice.range(-0.15, 0.25) * band.height
            let points = (0...5).map { i -> CGPoint in
                let k = CGFloat(i) / 5
                return CGPoint(x: x + lean * k * k + band.height * 0.04 * sin(k * 8 + x), y: band.minY + band.height * k * 1.1)
            }
            let duration = Double(dice.range(1.6, 3.2)) / pace
            FX.drifter(in: host, image: spark, size: size, points: points, duration: duration,
                       alpha: [0, 1, 0.8, 0], alphaTimes: [0, 0.1, 0.6, 1], scale: (1, 0.4),
                       offset: duration * Double(dice.next()))
        }
    }

    /// Waves that repeat every `length`, laid twice side by side so they can slide forever.
    private static func wavePath(width: CGFloat, level: CGFloat, amplitude: CGFloat, length: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let total = width + length
        let steps = Int(total / 6)
        path.move(to: CGPoint(x: 0, y: 0))
        for i in 0...steps {
            let x = total * CGFloat(i) / CGFloat(steps)
            path.addLine(to: CGPoint(x: x, y: level + amplitude * sin(x / length * 2 * .pi)))
        }
        path.addLine(to: CGPoint(x: total, y: 0))
        path.closeSubpath()
        return path
    }

    static func water(_ host: CALayer, _ pace: Double) {
        let w = host.bounds.width
        let band = digits(host)
        // Air above, pale; the water below gets deeper towards the bottom.
        base(host, [rgb(0x062C66), rgb(0x0E58B0), rgb(0x2C93E6), rgb(0xA6DEFF), rgb(0xEAF7FF)], [0, 0.28, 0.5, 0.64, 1])
        let level = band.minY + band.height * 0.6
        let layers: [(UInt32, CGFloat, CGFloat, Double, CGFloat)] = [
            // colour, alpha, height offset, seconds per wavelength, length
            (0x8AD6FF, 0.45, 0.045, 5.5, 0.9),
            (0x2E95E8, 0.6, 0.0, 4.0, 0.62),
            (0x1467C2, 0.55, -0.07, 3.2, 0.48),
        ]
        for (index, (hex, alpha, lift, seconds, lengthK)) in layers.enumerated() {
            let length = band.height * lengthK * 1.6
            let shape = CAShapeLayer()
            shape.frame = CGRect(x: 0, y: 0, width: w + length, height: host.bounds.height)
            shape.path = wavePath(width: w, level: level + band.height * lift, amplitude: band.height * 0.035, length: length)
            shape.fillColor = rgb(hex, alpha).cgColor
            let slide = CABasicAnimation(keyPath: "position.x")
            let start = (w + length) / 2
            slide.fromValue = index % 2 == 0 ? start - length : start
            slide.toValue = index % 2 == 0 ? start : start - length
            slide.duration = seconds / pace
            slide.repeatCount = .infinity
            FX.pace(slide)
            shape.add(slide, forKey: "slide")
            host.addSublayer(shape)
        }
        // Light dancing on the ground under the water.
        let below = CGRect(x: 0, y: 0, width: w, height: level - band.height * 0.04)
        flow(host, frame: below, color: rgb(0xBFEAFF), noise: caustics,
             tile: CGSize(width: band.height * 0.7, height: band.height * 0.5), direction: CGVector(dx: 1, dy: 0.25),
             seconds: 7 / pace, fade: [0.55, 0.4, 0.15], rate: 24)
        flow(host, frame: below, color: rgb(0x7FD3FF), noise: caustics,
             tile: CGSize(width: band.height * 0.5, height: band.height * 0.42), direction: CGVector(dx: -1, dy: 0.15),
             seconds: 5.5 / pace, fade: [0.45, 0.3, 0.1], rate: 24)
        // Bubbles rising under the surface.
        var dice = FX.Dice(0xB0B1)
        let bubble = FX.speck(rgb(0xE8F7FF), core: 0.55)
        for _ in 0..<max(8, Int(w / (band.height * 0.1))) {
            let size = band.height * dice.range(0.02, 0.05)
            let x = dice.next() * w
            let points = (0...4).map { i -> CGPoint in
                let k = CGFloat(i) / 4
                return CGPoint(x: x + band.height * 0.02 * sin(k * 9 + x), y: band.minY + (level - band.minY - band.height * 0.06) * k)
            }
            let duration = Double(dice.range(2.2, 4.2)) / pace
            FX.drifter(in: host, image: bubble, size: size, points: points, duration: duration,
                       alpha: [0, 0.8, 0.8, 0], alphaTimes: [0, 0.15, 0.85, 1],
                       offset: duration * Double(dice.next()))
        }
    }

    static func aurora(_ host: CALayer, _ pace: Double) {
        let w = host.bounds.width, h = host.bounds.height
        let band = digits(host)
        base(host, [rgb(0x0E2142), rgb(0x16325E), rgb(0x10264A)])
        var dice = FX.Dice(0xA0A0)
        // Clouds of colour drifting slowly.
        let colours: [UInt32] = [0x2EC5FF, 0x9B6BFF, 0x48F0C8, 0xFF6FD8, 0x5AA8FF]
        for (index, hex) in colours.enumerated() {
            let size = h * dice.range(1.0, 1.6)
            let light = CALayer()
            light.contents = FX.speck(rgb(hex), core: 0.3)
            light.bounds = CGRect(x: 0, y: 0, width: size * 1.6, height: size)
            let from = CGPoint(x: (CGFloat(index) + 0.5) / CGFloat(colours.count) * w, y: h * dice.range(0.25, 0.75))
            light.position = from
            light.opacity = 0.7
            let drift = CABasicAnimation(keyPath: "position")
            drift.fromValue = NSValue(point: from)
            drift.toValue = NSValue(point: CGPoint(x: from.x + dice.range(-0.25, 0.25) * w, y: h * dice.range(0.2, 0.8)))
            drift.duration = Double(dice.range(6, 12)) / pace
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            drift.timeOffset = drift.duration * Double(dice.next())
            FX.pace(drift, 24)
            light.add(drift, forKey: "drift")
            host.addSublayer(light)
        }
        // Curtains of green light, tall and wavering, sliding sideways.
        flow(host, frame: host.bounds, color: rgb(0x5CFFB8), noise: curtains,
             tile: CGSize(width: band.height * 0.6, height: band.height * 2.2), direction: CGVector(dx: 1, dy: 0.05),
             seconds: 12 / pace, fade: [0.2, 0.85, 0.7, 0.1], opacity: 0.8, rate: 24)
        flow(host, frame: host.bounds, color: rgb(0xB48CFF), noise: curtains,
             tile: CGSize(width: band.height * 0.45, height: band.height * 1.8), direction: CGVector(dx: -1, dy: 0),
             seconds: 16 / pace, fade: [0, 0.3, 0.75, 0.5], opacity: 0.6, rate: 24)
    }

    static func sheen(_ host: CALayer, _ pace: Double) {
        let w = host.bounds.width, h = host.bounds.height
        // A soft diagonal band of light that crosses, then rests a while.
        let band = CAGradientLayer()
        let bandWidth = max(h * 0.9, w * 0.22)
        band.bounds = CGRect(x: 0, y: 0, width: bandWidth, height: h * 2.2)
        band.colors = [NSColor.white.withAlphaComponent(0).cgColor, NSColor.white.withAlphaComponent(0.35).cgColor,
                       NSColor.white.withAlphaComponent(0.95).cgColor, NSColor.white.withAlphaComponent(0.35).cgColor,
                       NSColor.white.withAlphaComponent(0).cgColor]
        band.locations = [0, 0.3, 0.5, 0.7, 1]
        band.startPoint = CGPoint(x: 0, y: 0.5)
        band.endPoint = CGPoint(x: 1, y: 0.5)
        band.setAffineTransform(CGAffineTransform(rotationAngle: -0.35))
        band.position = CGPoint(x: -bandWidth, y: h / 2)
        let sweep = CAKeyframeAnimation(keyPath: "position.x")
        sweep.values = [-bandWidth, w + bandWidth, w + bandWidth]
        sweep.keyTimes = [0, 0.38, 1]
        sweep.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .linear)]
        sweep.duration = 6.5 / pace
        sweep.repeatCount = .infinity
        FX.pace(sweep)
        band.add(sweep, forKey: "sweep")
        host.addSublayer(band)
    }

    /// A small star: a bright point with a thin cross of light.
    static let glint: CGImage = {
        let side = 64
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let c = CGFloat(side) / 2
        let colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.35), CGColor(gray: 1, alpha: 0)] as CFArray
        let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.25, 1])!
        context.drawRadialGradient(gradient, startCenter: CGPoint(x: c, y: c), startRadius: 0,
                                   endCenter: CGPoint(x: c, y: c), endRadius: c * 0.45, options: [])
        for vertical in [false, true] {
            let ray = CGGradient(colorsSpace: space, colors: [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 0.9), CGColor(gray: 1, alpha: 0)] as CFArray,
                                 locations: [0, 0.5, 1])!
            context.saveGState()
            let rect = vertical ? CGRect(x: c - 1, y: 0, width: 2, height: CGFloat(side)) : CGRect(x: 0, y: c - 1, width: CGFloat(side), height: 2)
            context.clip(to: rect)
            context.drawLinearGradient(ray, start: vertical ? CGPoint(x: c, y: 0) : CGPoint(x: 0, y: c),
                                       end: vertical ? CGPoint(x: c, y: CGFloat(side)) : CGPoint(x: CGFloat(side), y: c), options: [])
            context.restoreGState()
        }
        return context.makeImage()!
    }()

    static func glitter(_ host: CALayer, _ pace: Double) {
        let w = host.bounds.width
        let band = digits(host)
        var dice = FX.Dice(0x611D)
        let spark = glint
        for _ in 0..<max(36, Int(w / (band.height * 0.018))) {
            let size = band.height * dice.range(0.08, 0.2)
            let glint = CALayer()
            glint.contents = spark
            glint.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            glint.position = CGPoint(x: dice.next() * w, y: band.minY + dice.next() * band.height)
            glint.opacity = 0
            let twinkle = CAKeyframeAnimation(keyPath: "opacity")
            twinkle.values = [0, 0, 1, 0, 0]
            twinkle.keyTimes = [0, 0.25, 0.45, 0.7, 1]
            twinkle.duration = Double(dice.range(1.8, 4.5)) / pace
            twinkle.repeatCount = .infinity
            twinkle.timeOffset = twinkle.duration * Double(dice.next())
            let pop = CAKeyframeAnimation(keyPath: "transform.scale")
            pop.values = [0.3, 0.3, 1, 0.3, 0.3]
            pop.keyTimes = twinkle.keyTimes
            let group = CAAnimationGroup()
            group.animations = [twinkle, pop]
            group.duration = twinkle.duration
            group.repeatCount = .infinity
            group.timeOffset = twinkle.timeOffset
            FX.pace(group, 24)
            glint.add(group, forKey: "twinkle")
            host.addSublayer(glint)
        }
    }

    static func snow(_ host: CALayer, _ pace: Double) {
        let w = host.bounds.width, h = host.bounds.height
        let band = digits(host)
        var dice = FX.Dice(0x5A0E)
        let flake = FX.speck(.white, core: 0.5)
        for _ in 0..<max(24, Int(w / (band.height * 0.035))) {
            let near = dice.next()
            let size = band.height * (0.04 + 0.07 * near)
            let x = dice.next() * w
            let points = (0...5).map { i -> CGPoint in
                let k = CGFloat(i) / 5
                return CGPoint(x: x + band.height * (0.05 * sin(k * 6 + x) + 0.12 * k), y: h + size - (h + size * 2) * k)
            }
            let duration = Double(2.5 + 3 * (1 - near)) / pace
            FX.drifter(in: host, image: flake, size: size, points: points, duration: duration,
                       alpha: [0, 0.95, 0.95, 0], alphaTimes: [0, 0.1, 0.9, 1],
                       offset: duration * Double(dice.next()))
        }
    }
}
