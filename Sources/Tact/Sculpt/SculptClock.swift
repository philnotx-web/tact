import AppKit
import CoreText
import SwiftUI
import simd

/// The figures of the clock as bodies: every digit turns to the pointer on its own, and
/// one that changes spins once around.
@MainActor
enum SculptGlyphs {
    struct Glyph {
        let texture: MTLTexture
        let halfExtent: SIMD2<Float>
        let top: Float
        /// Middle of the figure from its pen position on the baseline, in units (y up).
        let middle: SIMD2<Float>
    }

    struct Line {
        var items: [(id: String, x: Float, glyph: Glyph?)]
        /// In units: one unit is the font's size.
        var width: Float
        var ascent: Float
        var height: Float
    }

    private static var cache: [String: Glyph] = [:]
    private static let resolution = 340

    /// `text` set in `font`. Fullness swells the strokes before they are blown up.
    static func line(_ text: String, font: NSFont, key: String, fullness: Double) -> Line {
        let size = font.pointSize
        let digits = font.fontDescriptor.addingAttributes([.featureSettings: [[
            NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
            NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector
        ]]])
        let even = NSFont(descriptor: digits, size: size) ?? font
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: even]))
        var items: [(String, Float, Glyph?)] = []
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), points = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &points)
            let used = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
            for i in 0..<count {
                let id = "\(key)|\(glyphs[i])|\(Int(fullness * 50))"
                items.append((id, Float(points[i].x / size), glyph(glyphs[i], used, size: size, fullness: fullness, id: id)))
            }
        }
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        return Line(items: items, width: Float(width / size), ascent: Float(even.ascender / size),
                    height: Float((even.ascender - even.descender + even.leading) / size))
    }

    private static func glyph(_ g: CGGlyph, _ font: CTFont, size: CGFloat, fullness: Double, id: String) -> Glyph? {
        if let hit = cache[id] { return hit }
        guard let engine = SculptEngine.shared, let outline = CTFontCreatePathForGlyph(font, g, nil), !outline.isEmpty else { return nil }
        let swell = size * 0.11 * fullness
        var path = outline
        if swell > 0.2 {
            let rim = outline.copy(strokingWithWidth: swell, lineCap: .round, lineJoin: .round, miterLimit: 4)
            path = outline.union(rim, using: .winding)
        }
        let box = path.boundingBoxOfPath
        let field = SculptField(path: path, box: box, unit: size, resolution: resolution)
        guard let texture = engine.texture(field) else { return nil }
        // Dragging a slider makes many; only the last ones matter.
        if cache.count > 80 { cache.removeAll() }
        let made = Glyph(texture: texture, halfExtent: field.halfExtent, top: field.top,
                         middle: SIMD2(Float(box.midX / size), Float(box.midY / size)))
        cache[id] = made
        return made
    }
}

extension LockClockSettings {
    /// The skin of the figures.
    var sculptLook: SculptLook {
        let two = sculptTwoColors
        return SculptLook(material: sculptMaterial,
                          colorA: (two ? gradientStart : color).simd, colorB: (two ? gradientEnd : color).simd,
                          angle: Float(gradientAngle * .pi / 180), film: 1.4, opacity: Float(opacity))
    }

    var sculptFontKey: String { "\(font.rawValue)|\(family ?? "")|\(Int(weight * 200))|\(Int(width * 200))" }
}

struct SculptClock: NSViewRepresentable {
    let settings: LockClockSettings
    let text: String
    /// Distance of the time's line from the top.
    let top: CGFloat
    var rect: NSRect?
    var layer: DesktopBackdrop.Layer?

    func makeNSView(context: Context) -> SculptClockView { SculptClockView(frame: .zero) }

    func updateNSView(_ view: SculptClockView, context: Context) {
        view.show(settings, text: text, top: top, rect: rect, wall: layer)
    }
}

@MainActor
final class SculptClockView: SculptLayerView {
    private var settings = LockClockSettings()
    private var line = SculptGlyphs.Line(items: [], width: 0, ascent: 0, height: 0)
    /// Figures on their way out, by place counted from the right.
    private var leaving: [Int: SculptGlyphs.Glyph] = [:]
    /// 0…1 while a figure spins.
    private var spin: [Int: Double] = [:]
    private var top: CGFloat = 0
    private var wall: DesktopBackdrop.Layer?
    private var rect: NSRect?
    private var shown = ""

    func show(_ settings: LockClockSettings, text: String, top: CGFloat, rect: NSRect?, wall: DesktopBackdrop.Layer?) {
        let key = "\(settings)|\(text)|\(top)|\(rect?.debugDescription ?? "")|\(wall?.id.uuidString ?? "")"
        guard key != shown else { return }
        let sameFont = self.settings.sculptFontKey == settings.sculptFontKey && self.settings.sculptFullness == settings.sculptFullness
        let old = line.items
        self.settings = settings
        self.top = top
        self.rect = rect
        self.wall = wall
        line = SculptGlyphs.line(text, font: settings.timeFont, key: settings.sculptFontKey, fullness: settings.sculptFullness)
        // Nobody sees a turn behind other windows; the new time simply stands there.
        if !sameFont || !canMove { settle() }
        if sameFont, canMove, !old.isEmpty {
            for place in 0..<line.items.count {
                let new = line.items[line.items.count - 1 - place]
                let was = place < old.count ? old[old.count - 1 - place] : nil
                if was?.id != new.id {
                    leaving[place] = was?.glyph
                    spin[place] = 0
                }
            }
        }
        shown = key
        follows = settings.sculptFollows
        render()
        wake()
    }

    override func settle() {
        spin = [:]
        leaving = [:]
    }

    override func advance(_ dt: Double) -> Bool {
        for (place, t) in spin {
            let next = t + dt / 1.1
            spin[place] = next >= 1 ? nil : next
            if next >= 1 { leaving[place] = nil }
        }
        return !spin.isEmpty
    }

    override func picture(size: SIMD2<Float>, scale: Float) -> SculptEngine.Frame? {
        let em = Float(settings.size), pad = Float(settings.padding)
        let width = line.width * em
        let left: Float
        switch settings.alignment {
        case .leading: left = pad
        case .center: left = (size.x - width) / 2
        case .trailing: left = size.x - pad - width
        }
        let base = Float(top) + line.ascent * em
        var pieces: [SculptPiece] = []
        for (i, item) in line.items.enumerated() {
            let place = line.items.count - 1 - i
            var glyph = item.glyph
            var around: Float = 0
            if let t = spin[place] {
                // Half a turn with the old figure, half with the new; the swap happens edge-on.
                let k = Float(t * t * (3 - 2 * t))
                if k < 0.5 {
                    glyph = leaving[place]
                    around = k * .pi
                } else {
                    around = (k - 1) * .pi
                }
            }
            guard let glyph else { continue }
            let center = SIMD2(left + (item.x + glyph.middle.x) * em, base - glyph.middle.y * em)
            let look = facing(CGPoint(x: CGFloat(center.x), y: CGFloat(center.y)))
            pieces.append(SculptPiece(field: glyph.texture, halfExtent: glyph.halfExtent, top: glyph.top, center: center, scale: em,
                                      depth: Float(0.55 + settings.sculptDepth * 0.9),
                                      turn: sculptTurn(yaw: look.yaw + around, pitch: look.pitch)))
        }
        var u = uniforms(size: size, scale: scale, look: settings.sculptLook)
        u.span = SIMD4(left, Float(top) + (line.ascent - 0.75) * em, left + width, base)
        // The skin's pattern counts in units of the figure's height, not of the font.
        let glass = settings.sculptMaterial == .glass
        u.wall = glass ? SculptWall.mapping(wall, rect: rect) : .zero
        return SculptEngine.Frame(subject: .pieces(pieces), uniforms: u, wall: glass ? SculptWall.texture(wall) : nil)
    }
}

/// A still sample of figures in a material, for tiles in the Studio.
@MainActor
enum SculptSample {
    private static var cache: [String: CGImage] = [:]

    static func image(_ text: String, settings: LockClockSettings, size: CGSize) -> CGImage? {
        guard let engine = SculptEngine.shared else { return nil }
        let key = "\(text)|\(settings.sculptFontKey)|\(settings.sculptLook)|\(settings.sculptDepth)|\(settings.sculptFullness)|\(size)"
        if let hit = cache[key] { return hit }
        let line = SculptGlyphs.line(text, font: settings.nsFont(size: 200), key: settings.sculptFontKey, fullness: settings.sculptFullness)
        guard line.width > 0 else { return nil }
        let em = min(Float(size.height) / 0.95, Float(size.width) * 0.9 / line.width)
        let left = (Float(size.width) - line.width * em) / 2, base = Float(size.height) / 2 + 0.355 * em
        let pieces = line.items.compactMap { item -> SculptPiece? in
            guard let g = item.glyph else { return nil }
            return SculptPiece(field: g.texture, halfExtent: g.halfExtent, top: g.top,
                               center: SIMD2(left + (item.x + g.middle.x) * em, base - g.middle.y * em), scale: em,
                               depth: Float(0.55 + settings.sculptDepth * 0.9), turn: sculptTurn(yaw: -0.18, pitch: 0.10))
        }
        var u = SculptUniforms()
        u.view = SIMD4(Float(size.width), Float(size.height), 2, 0)
        u.light = SculptUniforms.key()
        var look = settings.sculptLook
        look.opacity = 1
        u.set(look)
        u.span = SIMD4(left, base - 0.75 * em, left + line.width * em, base)
        u.extra.w = 0.6
        let layer = DesktopBackdrop.shared.layers.first
        let glass = settings.sculptMaterial == .glass
        if glass { u.wall = SIMD4(0.4, 0.4, 0.001, 0.0018) }
        guard let image = engine.image(.pieces(pieces), u, wall: glass ? SculptWall.texture(layer) : nil, width: Int(size.width * 2), height: Int(size.height * 2)) else { return nil }
        if cache.count > 120 { cache.removeAll() }
        // Without the wallpaper the glass is not final yet.
        if !glass || layer?.glass != nil { cache[key] = image }
        return image
    }
}
