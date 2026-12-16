import AppKit
import QuartzCore

// MARK: - Ambience
//
// Quiet motion on the desktop, behind the widgets: dust drifting down, snow, embers
// rising from a faint glow, fireflies, slow waves along the bottom, fish passing by.
// Everything is Core Animation (emitters and keyframes), so the render server draws
// it on the GPU and Tact itself does nothing per frame.

enum AmbienceEffect: String, Codable, CaseIterable, Identifiable {
    case dust, snow, embers, fireflies, waves, fish

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dust: return "Dust"
        case .snow: return "Snow"
        case .embers: return "Embers"
        case .fireflies: return "Fireflies"
        case .waves: return "Waves"
        case .fish: return "Fish"
        }
    }

    var symbol: String {
        switch self {
        case .dust: return "sparkle"
        case .snow: return "snowflake"
        case .embers: return "flame.fill"
        case .fireflies: return "sparkles"
        case .waves: return "water.waves"
        case .fish: return "fish.fill"
        }
    }

    var blurb: String {
        switch self {
        case .dust: return "Fine specks drifting down through the light."
        case .snow: return "Soft flakes falling, a little wind."
        case .embers: return "Sparks rising from a faint glow along the bottom."
        case .fireflies: return "Small lights that glow up and fade."
        case .waves: return "Slow waves of light along the bottom."
        case .fish: return "Quiet silhouettes swimming past."
        }
    }
}

enum AmbienceTint: String, Codable, CaseIterable, Identifiable {
    case wallpaper, white, custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .wallpaper: return "From Wallpaper"
        case .white: return "White"
        case .custom: return "Colour"
        }
    }
}

struct AmbienceSettings: Codable, Equatable {
    var isEnabled = false
    var effect: AmbienceEffect = .dust
    /// How much: 0 a few, 1 many.
    var amount = 0.45
    /// How fast it moves.
    var speed = 0.4
    /// How visible it is; low by default, it should be felt more than seen.
    var visibility = 0.55
    var tint: AmbienceTint = .wallpaper
    var color = RGBA(hex: 0xBFD8FF)

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AmbienceSettings()
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback }
        isEnabled = read(.isEnabled, d.isEnabled)
        effect = read(.effect, d.effect)
        amount = read(.amount, d.amount)
        speed = read(.speed, d.speed)
        visibility = read(.visibility, d.visibility)
        tint = read(.tint, d.tint)
        color = read(.color, d.color)
    }
}

/// Draws one effect into its layer. Rebuilt whenever a setting changes; nothing runs per frame.
final class AmbienceView: NSView {
    private var key = ""

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        if let settings = current { build(settings, tint: currentTint, force: true) }
    }

    private var current: AmbienceSettings?
    private var currentTint: NSColor = .white
    /// Where the visible bottom is (the top of the Dock), in points from the bottom.
    private var floor: CGFloat = 0

    /// Shows `settings` in `tint`; does nothing if nothing changed.
    func show(_ settings: AmbienceSettings, tint: NSColor, floor: CGFloat = 0) {
        current = settings
        currentTint = tint
        self.floor = floor
        build(settings, tint: tint, force: false)
    }

    /// Stops everything (sparing the GPU while nobody sees it).
    func clear() {
        key = ""
        layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
    }

    private func build(_ s: AmbienceSettings, tint: NSColor, force: Bool) {
        guard let root = layer, bounds.width > 10 else { return }
        let newKey = "\(s.effect.rawValue)|\(s.amount)|\(s.speed)|\(s.visibility)|\(tint.description)|\(bounds.size)|\(floor)"
        guard force || newKey != key else { return }
        key = newKey
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        let host = CALayer()
        host.frame = bounds
        host.opacity = Float(0.25 + 0.75 * s.visibility)
        // Fade each piece on its own: group opacity would render the whole screen offscreen every frame.
        host.allowsGroupOpacity = false
        root.addSublayer(host)
        switch s.effect {
        case .dust: AmbienceEffects.dust(in: host, s, tint: tint)
        case .snow: AmbienceEffects.snow(in: host, s, tint: tint)
        case .embers: AmbienceEffects.embers(in: host, s, floor: floor)
        case .fireflies: AmbienceEffects.fireflies(in: host, s, tint: tint)
        case .waves: AmbienceEffects.waves(in: host, s, tint: tint, floor: floor)
        case .fish: AmbienceEffects.fish(in: host, s, tint: tint)
        }
        CATransaction.commit()
    }
}

enum AmbienceEffects {
    // Everything here is built so the window server redraws as little as it can:
    // each speck is its own small layer (only its few pixels change, never the whole
    // screen), and every animation is held to a slow frame rate, since the motion is
    // slow and the screen may refresh at 120 or 240 Hz.

    /// Frames a second for the effects; more would cost without looking smoother.
    static let fps: Float = 30

    static func pace(_ animation: CAAnimation, _ rate: Float = fps) {
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: min(10, rate), maximum: rate, preferred: rate)
    }

    /// A soft round speck in `color`: bright in the middle, gone at the edge.
    static func speck(_ color: NSColor, core: CGFloat = 0.35) -> CGImage {
        let side = 48
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let c = color.usingColorSpace(.sRGB) ?? color
        let colors = [c.withAlphaComponent(1).cgColor, c.withAlphaComponent(0.4).cgColor, c.withAlphaComponent(0).cgColor] as CFArray
        let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, core, 1])!
        let center = CGPoint(x: side / 2, y: side / 2)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: CGFloat(side) / 2, options: [])
        return context.makeImage()!
    }

    /// The same numbers every time, so an effect looks the same after each rebuild.
    struct Dice {
        private var state: UInt64
        init(_ seed: UInt64) { state = seed }
        mutating func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(Double(state >> 11) / Double(1 << 53))
        }
        mutating func range(_ low: CGFloat, _ high: CGFloat) -> CGFloat { low + (high - low) * next() }
    }

    /// How many pieces for this screen: `base` on a 1600 pt wide one.
    private static func count(_ base: CGFloat, _ host: CALayer) -> Int {
        max(4, Int((base * host.bounds.width / 1600).rounded()))
    }

    /// One speck drifting along `points` forever, starting part way so the screen is never empty.
    static func drifter(in host: CALayer, image: CGImage, size: CGFloat, points: [CGPoint], duration: Double,
                                alpha: [Float], alphaTimes: [NSNumber], scale: (CGFloat, CGFloat)? = nil, offset: Double,
                                aspect: CGFloat = 1) {
        let layer = CALayer()
        layer.contents = image
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size * aspect)
        layer.position = points[0]
        layer.opacity = 0
        let move = CAKeyframeAnimation(keyPath: "position")
        let path = CGMutablePath()
        path.move(to: points[0])
        // Smooth through the points, so the drift sways instead of zig-zagging.
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
        }
        path.addLine(to: points[points.count - 1])
        move.path = path
        move.calculationMode = .paced
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = alpha
        fade.keyTimes = alphaTimes
        var animations: [CAAnimation] = [move, fade]
        if let scale {
            let shrink = CABasicAnimation(keyPath: "transform.scale")
            shrink.fromValue = scale.0
            shrink.toValue = scale.1
            animations.append(shrink)
        }
        let group = CAAnimationGroup()
        group.animations = animations
        group.duration = duration
        group.repeatCount = .infinity
        group.timeOffset = offset
        pace(group)
        layer.add(group, forKey: "drift")
        host.addSublayer(layer)
    }

    static func dust(in host: CALayer, _ s: AmbienceSettings, tint: NSColor) {
        let w = host.bounds.width, h = host.bounds.height
        var dice = Dice(0xD057)
        let image = speck(tint)
        for _ in 0..<count(24 + 90 * s.amount, host) {
            let near = dice.next()
            let size = 2.5 + 5 * near * near
            let speed = (8 + 26 * s.speed) * (0.6 + 0.8 * near)
            let x = dice.range(-0.05, 1.05) * w
            let sway = dice.range(10, 40)
            let drift = dice.range(-0.15, 0.35) * h * 0.3
            let steps = 6
            let points = (0...steps).map { i -> CGPoint in
                let k = CGFloat(i) / CGFloat(steps)
                return CGPoint(x: x + drift * k + sway * sin(k * 5 + near * 6), y: h + 8 - (h + 16) * k)
            }
            let duration = Double((h + 16) / speed)
            let peak = Float(0.35 + 0.5 * near) * Float(dice.range(0.6, 1))
            drifter(in: host, image: image, size: size, points: points, duration: duration,
                    alpha: [0, peak, peak * 0.6, peak, 0], alphaTimes: [0, 0.12, 0.5, 0.85, 1],
                    offset: duration * Double(dice.next()))
        }
    }

    static func snow(in host: CALayer, _ s: AmbienceSettings, tint: NSColor) {
        let w = host.bounds.width, h = host.bounds.height
        var dice = Dice(0x5A0F)
        let image = speck(tint, core: 0.5)
        for _ in 0..<count(20 + 80 * s.amount, host) {
            // Near flakes are bigger, faster and brighter than far ones.
            let near = dice.next()
            let size = 3 + 10 * near * near
            let speed = (16 + 40 * s.speed) * (0.5 + near)
            let x = dice.range(-0.1, 1.0) * w
            let wind = w * 0.06 * (0.4 + near)
            let steps = 8
            let wobble = dice.range(6, 22)
            let points = (0...steps).map { i -> CGPoint in
                let k = CGFloat(i) / CGFloat(steps)
                return CGPoint(x: x + wind * k + wobble * sin(k * 9 + near * 4), y: h + 12 - (h + 24) * k)
            }
            let duration = Double((h + 24) / speed)
            let peak = Float(0.3 + 0.45 * near)
            drifter(in: host, image: image, size: size, points: points, duration: duration,
                    alpha: [0, peak, peak, 0], alphaTimes: [0, 0.06, 0.9, 1],
                    offset: duration * Double(dice.next()))
        }
    }

    static func embers(in host: CALayer, _ s: AmbienceSettings, floor: CGFloat) {
        let w = host.bounds.width, h = host.bounds.height
        // A faint glow along the bottom that breathes, like a fire just out of sight.
        for (index, height) in [280.0, 160.0].enumerated() {
            let glow = CAGradientLayer()
            glow.frame = CGRect(x: 0, y: max(0, floor - 30), width: w, height: height)
            glow.colors = [NSColor(srgbRed: 1, green: 0.42, blue: 0.12, alpha: index == 0 ? 0.13 : 0.1).cgColor,
                           NSColor(srgbRed: 1, green: 0.3, blue: 0.05, alpha: 0).cgColor]
            glow.startPoint = CGPoint(x: 0.5, y: 0)
            glow.endPoint = CGPoint(x: 0.5, y: 1)
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.55
            breathe.toValue = 1
            breathe.duration = index == 0 ? 2.6 : 1.7
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            // A wide layer: breathing slowly needs only a few frames a second.
            pace(breathe, 12)
            glow.add(breathe, forKey: "breathe")
            host.addSublayer(glow)
        }
        var dice = Dice(0xE3B5)
        let hot = speck(NSColor(srgbRed: 1, green: 0.78, blue: 0.4, alpha: 1), core: 0.3)
        let warm = speck(NSColor(srgbRed: 1, green: 0.5, blue: 0.18, alpha: 1), core: 0.3)
        for _ in 0..<count(22 + 70 * s.amount, host) {
            let size = dice.range(3, 8)
            let rise = h * dice.range(0.18, 0.6)
            let speed = (24 + 54 * s.speed) * dice.range(0.6, 1.3)
            let x = dice.range(0, 1) * w
            let lean = dice.range(-60, 90)
            let flutter = dice.range(6, 26)
            let steps = 7
            let points = (0...steps).map { i -> CGPoint in
                let k = CGFloat(i) / CGFloat(steps)
                return CGPoint(x: x + lean * k * k + flutter * sin(k * 7 + size), y: floor - 4 + rise * k)
            }
            let duration = Double(rise / speed)
            drifter(in: host, image: dice.next() < 0.45 ? hot : warm, size: size, points: points, duration: duration,
                    alpha: [0, 1, 0.7, 0], alphaTimes: [0, 0.08, 0.55, 1], scale: (1, 0.35),
                    // Each spark flies, then waits a moment below sight before the next.
                    offset: duration * Double(dice.next()))
        }
    }

    static func fireflies(in host: CALayer, _ s: AmbienceSettings, tint: NSColor) {
        let w = host.bounds.width, h = host.bounds.height
        var dice = Dice(0xF1E5)
        let image = speck(tint, core: 0.22)
        for _ in 0..<count(10 + 34 * s.amount, host) {
            let size = dice.range(10, 24)
            let fly = CALayer()
            fly.contents = image
            fly.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            fly.position = CGPoint(x: dice.next() * w, y: dice.next() * h)
            fly.opacity = 0
            let duration = Double(dice.range(4, 9)) / (0.5 + s.speed)
            let glow = CAKeyframeAnimation(keyPath: "opacity")
            glow.values = [0, 0.9, 0.6, 1, 0]
            glow.keyTimes = [0, 0.3, 0.55, 0.75, 1]
            let drift = CABasicAnimation(keyPath: "position")
            drift.byValue = NSValue(point: NSPoint(x: dice.range(-60, 60), y: dice.range(-25, 50)))
            let group = CAAnimationGroup()
            group.animations = [glow, drift]
            group.duration = duration
            group.repeatCount = .infinity
            group.timeOffset = Double(dice.next()) * duration
            group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pace(group)
            fly.add(group, forKey: "live")
            host.addSublayer(fly)
        }
    }

    /// A wave across the width: `phase` moves it along, `base` is its height above the bottom.
    private static func wave(width: CGFloat, base: CGFloat, amplitude: CGFloat, length: CGFloat, phase: CGFloat, closed: Bool) -> CGPath {
        let path = CGMutablePath()
        let steps = 64
        for i in 0...steps {
            let x = width * CGFloat(i) / CGFloat(steps)
            let y = base + amplitude * sin(x / length * 2 * .pi + phase) + amplitude * 0.35 * sin(x / (length * 0.47) * 2 * .pi - phase * 1.3)
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        if closed {
            path.addLine(to: CGPoint(x: width, y: 0))
            path.addLine(to: CGPoint(x: 0, y: 0))
            path.closeSubpath()
        }
        return path
    }

    static func waves(in host: CALayer, _ s: AmbienceSettings, tint: NSColor, floor: CGFloat) {
        let w = host.bounds.width, h = host.bounds.height
        let layers = 2 + Int((s.amount * 2).rounded())
        for index in 0..<layers {
            let k = CGFloat(index) / CGFloat(max(layers - 1, 1))
            let base = h * (0.04 + 0.1 * (1 - k))
            let amplitude = h * (0.012 + 0.012 * (1 - k))
            let length = w * (0.42 + 0.3 * k)
            let duration = Double(16 + 10 * k) / (0.4 + s.speed * 1.6)
            // Only the band the waves live in; the rest of the screen stays untouched.
            let band = CGRect(x: 0, y: floor, width: w, height: base + amplitude * 3)
            let frames = 12
            func paths(closed: Bool) -> [CGPath] {
                (0...frames).map { f in wave(width: w, base: base, amplitude: amplitude, length: length,
                                             phase: CGFloat(f) / CGFloat(frames) * 2 * .pi * (index % 2 == 0 ? 1 : -1), closed: closed) }
            }
            func animation(_ values: [CGPath]) -> CAKeyframeAnimation {
                let move = CAKeyframeAnimation(keyPath: "path")
                move.values = values
                move.duration = duration
                move.repeatCount = .infinity
                move.calculationMode = .linear
                move.timeOffset = duration * Double(k) * 0.37
                pace(move, 24)
                return move
            }
            // The body: light fading upwards, cut by the moving wave.
            let fill = CAGradientLayer()
            fill.frame = band
            fill.colors = [tint.withAlphaComponent(0.07 + 0.03 * (1 - k)).cgColor, tint.withAlphaComponent(0).cgColor]
            fill.startPoint = CGPoint(x: 0.5, y: 0)
            fill.endPoint = CGPoint(x: 0.5, y: 1)
            let mask = CAShapeLayer()
            mask.frame = fill.bounds
            mask.path = paths(closed: true)[0]
            mask.add(animation(paths(closed: true)), forKey: "wave")
            fill.mask = mask
            host.addSublayer(fill)
            // The crest: a fine line of light.
            let crest = CAShapeLayer()
            crest.frame = band
            crest.fillColor = nil
            crest.strokeColor = tint.withAlphaComponent(0.16 + 0.08 * (1 - k)).cgColor
            crest.lineWidth = 1
            crest.path = paths(closed: false)[0]
            crest.add(animation(paths(closed: false)), forKey: "wave")
            host.addSublayer(crest)
        }
    }

    /// A fish facing right.
    private static func fishBody(length: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let half = length * 0.17
        path.move(to: CGPoint(x: length * 0.5, y: 0))
        path.addCurve(to: CGPoint(x: -length * 0.22, y: 0), control1: CGPoint(x: length * 0.38, y: half * 1.6), control2: CGPoint(x: -length * 0.05, y: half * 1.2))
        path.addCurve(to: CGPoint(x: length * 0.5, y: 0), control1: CGPoint(x: -length * 0.05, y: -half * 1.2), control2: CGPoint(x: length * 0.38, y: -half * 1.6))
        return path
    }

    private static func fishTail(length: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addQuadCurve(to: CGPoint(x: -length * 0.3, y: length * 0.16), control: CGPoint(x: -length * 0.12, y: length * 0.02))
        path.addQuadCurve(to: CGPoint(x: -length * 0.3, y: -length * 0.16), control: CGPoint(x: -length * 0.22, y: 0))
        path.addQuadCurve(to: .zero, control: CGPoint(x: -length * 0.12, y: -length * 0.02))
        return path
    }

    static func fish(in host: CALayer, _ s: AmbienceSettings, tint: NSColor) {
        let w = host.bounds.width, h = host.bounds.height
        var dice = Dice(0xF15A)
        for index in 0..<(3 + Int(9 * s.amount)) {
            let depth = dice.next()
            // Nearer fish are bigger, brighter and faster.
            let length = dice.range(34, 80) * (0.7 + 0.5 * (1 - depth))
            let fish = CALayer()
            fish.bounds = CGRect(x: -length, y: -length, width: length * 2, height: length * 2)
            let color = tint.withAlphaComponent(0.1 + 0.14 * (1 - depth)).cgColor
            let body = CAShapeLayer()
            body.path = fishBody(length: length)
            body.fillColor = color
            let tail = CAShapeLayer()
            tail.path = fishTail(length: length)
            tail.fillColor = color
            tail.position = CGPoint(x: -length * 0.2, y: 0)
            let swish = CABasicAnimation(keyPath: "transform.rotation.z")
            swish.fromValue = -0.32
            swish.toValue = 0.32
            swish.duration = 0.45 + Double(dice.next()) * 0.35
            swish.autoreverses = true
            swish.repeatCount = .infinity
            swish.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pace(swish)
            tail.add(swish, forKey: "swish")
            fish.addSublayer(tail)
            fish.addSublayer(body)
            // A wandering path from one side of the screen to the other.
            let leftToRight = index % 2 == 0
            let y0 = h * dice.range(0.12, 0.88), y1 = h * dice.range(0.12, 0.88)
            let start = CGPoint(x: leftToRight ? -length * 2 : w + length * 2, y: y0)
            let end = CGPoint(x: leftToRight ? w + length * 2 : -length * 2, y: y1)
            let path = CGMutablePath()
            path.move(to: start)
            path.addCurve(to: end,
                          control1: CGPoint(x: w * (leftToRight ? 0.3 : 0.7), y: h * dice.range(0.1, 0.9)),
                          control2: CGPoint(x: w * (leftToRight ? 0.7 : 0.3), y: h * dice.range(0.1, 0.9)))
            let swim = CAKeyframeAnimation(keyPath: "position")
            swim.path = path
            swim.rotationMode = .rotateAuto
            swim.calculationMode = .paced
            let speed = (18 + 46 * s.speed) * (0.6 + 0.6 * (1 - depth))
            swim.duration = Double((w + length * 4) / speed)
            swim.repeatCount = .infinity
            swim.timeOffset = swim.duration * Double(dice.next())
            pace(swim)
            fish.add(swim, forKey: "swim")
            fish.position = start
            host.addSublayer(fish)
        }
    }
}
