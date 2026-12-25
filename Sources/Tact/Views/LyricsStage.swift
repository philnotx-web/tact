import AppKit
import CoreImage
import SwiftUI

/// Draws lines of lyrics and moves them. Every line is drawn once, sharp and out of focus,
/// and Core Animation does the rest: while the lines move, Tact itself has nothing to do.
struct LyricsStage: NSViewRepresentable {
    /// One line and where it belongs right now.
    struct Item: Equatable {
        var line: LyricLine
        var size: CGFloat
        /// 0: as many as it takes.
        var rows = 0
        var y: CGFloat
        var height: CGFloat
        var opacity: Float
        /// 0 in focus, 1 a little out of focus, 2 far out.
        var soft: CGFloat = 0
        var scale: CGFloat = 1
        /// The further back, the later it starts to move.
        var turn = 0
    }

    struct Scene: Equatable {
        var items: [Item]
        /// The line being sung, for the dots of a pause.
        var active: Int?
        var dots: Int
        var typeface: FontChoice
        var width: CGFloat
        var softness: CGFloat = 1
        /// Fades out at the top and bottom over this part of the height.
        var edge: CGFloat = 0
        /// Where new lines come from and old ones go.
        var travel: CGFloat = 0
        /// Changes at once: while scrolling, behind other windows, on low power.
        var still = false
    }

    let scene: Scene
    /// The words' colour; follows light and dark if there is none.
    var colour: NSColor?

    func makeNSView(context: Context) -> LyricsStageView { LyricsStageView() }

    func updateNSView(_ view: LyricsStageView, context: Context) {
        view.show(scene, colour: colour ?? (context.environment.colorScheme == .dark ? NSColor(white: 1, alpha: 0.88) : NSColor(white: 0, alpha: 0.85)))
    }
}

final class LyricsStageView: NSView {
    private var scene: LyricsStage.Scene?
    private var colour: NSColor = .white
    private var lines: [Key: LineLayer] = [:]
    private var fade: CAGradientLayer?
    private let stage = CALayer()

    private struct Key: Hashable {
        var id: Int
        var text: String
        var size: CGFloat
        var rows: Int
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(stage)
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        quietly {
            stage.frame = bounds
            fade?.frame = bounds
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        guard let scale = window?.backingScaleFactor, lines.values.contains(where: { $0.contentsScale != scale }) else { return }
        redraw()
    }

    private func redraw() {
        lines.values.forEach { $0.removeFromSuperlayer() }
        lines = [:]
        if let scene { place(scene, still: true) }
    }

    private func quietly(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    func show(_ next: LyricsStage.Scene, colour: NSColor) {
        guard next != scene || colour != self.colour else { return }
        let before = scene
        let repaint = before.map { $0.typeface != next.typeface || $0.width != next.width || $0.softness != next.softness } ?? true
            || colour != self.colour
        scene = next
        self.colour = colour
        if repaint {
            lines.values.forEach { $0.removeFromSuperlayer() }
            lines = [:]
        }
        quietly {
            if next.edge > 0 {
                let gradient = fade ?? CAGradientLayer()
                gradient.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]
                gradient.locations = [0.02, next.edge, 1 - next.edge, 0.98].map { NSNumber(value: Double($0)) }
                gradient.frame = bounds
                fade = gradient
                layer?.mask = gradient
            } else if fade != nil {
                fade = nil
                layer?.mask = nil
            }
        }
        place(next, still: next.still || repaint)
    }

    // MARK: Placing

    private func place(_ scene: LyricsStage.Scene, still: Bool) {
        let scale = window?.backingScaleFactor ?? 2
        var stale = lines
        quietly {
            for item in scene.items {
                let key = Key(id: item.line.id, text: item.line.text, size: item.size, rows: item.rows)
                stale[key] = nil
                if let layer = lines[key] {
                    layer.move(to: item, still: still)
                    layer.light(item.line.id == scene.active ? scene.dots : 0, still: still)
                } else {
                    let layer = LineLayer(item, font: scene.typeface.nsFont(size: item.size, weight: .bold), colour: colour, width: scene.width,
                                          softness: scene.softness, scale: scale)
                    // The same line in another size takes over from where that one stands.
                    let twin = lines.first { $0.key.id == item.line.id && $0.key.text == item.line.text }?.value
                    var start = item
                    start.opacity = 0
                    start.y = twin?.item.y ?? item.y + scene.travel
                    layer.move(to: still ? item : start, still: true)
                    stage.addSublayer(layer)
                    lines[key] = layer
                    if !still { layer.move(to: item, still: false) }
                    layer.light(item.line.id == scene.active ? scene.dots : 0, still: true)
                }
            }
            for (key, layer) in stale {
                lines[key] = nil
                if still {
                    layer.removeFromSuperlayer()
                } else {
                    var end = layer.item
                    end.opacity = 0
                    end.y = scene.items.first { $0.line.id == key.id }?.y ?? end.y - scene.travel
                    layer.leave(to: end)
                }
            }
        }
    }
}

/// One line: its words in focus and twice out of focus, one on top of the other.
private final class LineLayer: CALayer {
    private(set) var item: LyricsStage.Item
    private var pictures: [CALayer] = []
    private var lamps: [CALayer] = []

    init(_ item: LyricsStage.Item, font: NSFont, colour: NSColor, width: CGFloat, softness: CGFloat, scale: CGFloat) {
        self.item = item
        super.init()
        contentsScale = scale
        anchorPoint = CGPoint(x: 0, y: 0.5)
        bounds = CGRect(x: 0, y: 0, width: width, height: item.height)
        if item.line.isPause {
            let size = (item.size * 0.38).rounded()
            for dot in 0..<3 {
                let lamp = CALayer()
                lamp.frame = CGRect(x: CGFloat(dot) * size * 1.58, y: (item.height - size) / 2, width: size, height: size)
                lamp.cornerRadius = size / 2
                lamp.backgroundColor = colour.cgColor
                lamp.opacity = 0.3
                addSublayer(lamp)
                lamps.append(lamp)
            }
        } else {
            let radii = [0, 0.04, 0.095].map { $0 * item.size * softness }
            let pad = ceil(radii[2] * 2.6)
            let images = LyricsInk.draw(item.line.text, font: font, colour: colour, size: CGSize(width: width, height: item.height), rows: item.rows,
                                        radii: softness > 0 ? radii : [0], pad: pad, scale: scale)
            for image in images {
                let picture = CALayer()
                picture.contents = image
                picture.contentsScale = scale
                picture.frame = bounds.insetBy(dx: -pad, dy: -pad)
                picture.opacity = 0
                addSublayer(picture)
                pictures.append(picture)
            }
        }
    }

    override init(layer: Any) {
        item = (layer as? LineLayer)?.item ?? LyricsStage.Item(line: LyricLine(id: 0, time: 0, text: ""), size: 1, y: 0, height: 1, opacity: 0)
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { nil }

    func move(to next: LyricsStage.Item, still: Bool) {
        let delay = 0.035 * Double(min(max(next.turn, 0), 6))
        set(self, "position.y", next.y + next.height / 2, still: still, delay: delay)
        set(self, "transform.scale", next.scale, still: still, delay: delay)
        set(self, "opacity", CGFloat(next.opacity), still: still, delay: delay)
        // Out of focus, one picture hands over to the next.
        let weights = [1 - next.soft, 1 - abs(next.soft - 1), next.soft - 1].map { min(max($0, 0), 1) }
        for (picture, weight) in zip(pictures, pictures.count == 1 ? [1] : weights) {
            set(picture, "opacity", weight, still: still, delay: delay)
        }
        item = next
    }

    func light(_ count: Int, still: Bool) {
        for (i, lamp) in lamps.enumerated() { set(lamp, "opacity", i < count ? 1 : 0.3, still: still, delay: 0, slow: true) }
    }

    func leave(to end: LyricsStage.Item) {
        move(to: end, still: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in self?.removeFromSuperlayer() }
    }

    private func set(_ layer: CALayer, _ path: String, _ value: CGFloat, still: Bool, delay: Double, slow: Bool = false) {
        let old = (layer.value(forKeyPath: path) as? NSNumber)?.doubleValue ?? 0
        if still {
            layer.removeAnimation(forKey: path)
        } else {
            guard abs(old - Double(value)) > 0.0005 else { return }
            let animation: CABasicAnimation
            if path == "opacity" {
                animation = CABasicAnimation(keyPath: path)
                animation.duration = slow ? 0.9 : 0.4
                animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            } else {
                // Settles softly, without swinging.
                let spring = CASpringAnimation(keyPath: path)
                spring.mass = 1
                spring.stiffness = 103
                spring.damping = 17.5
                spring.duration = min(spring.settlingDuration, 1.4)
                animation = spring
            }
            // From where it is on screen, also in the middle of another move.
            animation.fromValue = layer.presentation()?.value(forKeyPath: path) ?? old
            animation.toValue = value
            animation.beginTime = CACurrentMediaTime() + delay
            animation.fillMode = .backwards
            layer.add(animation, forKey: path)
        }
        layer.setValue(value, forKeyPath: path)
    }
}

/// Measures and draws the words.
enum LyricsInk {
    private static var known: [String: CGFloat] = [:]
    private static let lens = CIContext(options: [.cacheIntermediates: false])

    static func row(_ font: NSFont) -> CGFloat { ceil(font.ascender - font.descender + font.leading) }

    private static func words(_ text: String, font: NSFont, colour: NSColor = .white) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        // No single word alone in the last row if it can be helped.
        paragraph.lineBreakStrategy = .standard
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: colour, .paragraphStyle: paragraph])
    }

    static func width(_ text: String, font: NSFont) -> CGFloat { ceil(words(text, font: font).size().width) }

    static func height(_ text: String, width: CGFloat, font: NSFont) -> CGFloat {
        let key = "\(font.fontName) \(font.pointSize) \(Int(width)) \(text)"
        if let height = known[key] { return height }
        let box = words(text, font: font).boundingRect(with: NSSize(width: max(width, 10), height: .greatestFiniteMagnitude),
                                                       options: [.usesLineFragmentOrigin, .usesFontLeading])
        if known.count > 1500 { known.removeAll() }
        known[key] = ceil(box.height)
        return ceil(box.height)
    }

    /// The words once per radius, each that far out of focus.
    static func draw(_ text: String, font: NSFont, colour: NSColor, size: CGSize, rows: Int, radii: [CGFloat], pad: CGFloat, scale: CGFloat) -> [CGImage] {
        let full = CGSize(width: size.width + pad * 2, height: size.height + pad * 2)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: max(1, Int((full.width * scale).rounded())), height: max(1, Int((full.height * scale).rounded())),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        var options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        if rows > 0 { options.insert(.truncatesLastVisibleLine) }
        words(text, font: font, colour: colour).draw(with: CGRect(x: pad, y: pad, width: size.width, height: size.height + (rows > 0 ? 1 : 4)), options: options)
        NSGraphicsContext.restoreGraphicsState()
        guard let sharp = context.makeImage() else { return [] }
        return radii.map { radius in
            guard radius > 0 else { return sharp }
            let picture = CIImage(cgImage: sharp)
            let soft = picture.clampedToExtent().applyingGaussianBlur(sigma: radius * scale).cropped(to: picture.extent)
            return lens.createCGImage(soft, from: picture.extent, format: .RGBA8, colorSpace: space) ?? sharp
        }
    }
}
