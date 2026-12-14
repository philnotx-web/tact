// Draws Tact's wallpapers: the "tact." wordmark and soft color fields.
// Run: swift Tools/wallpapers.swift <output folder>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/wallpapers")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ name: String, width: Int, height: Int, draw: (CGContext, CGSize) -> Void) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    draw(ctx, CGSize(width: width, height: height))
    NSGraphicsContext.restoreGraphicsState()
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    let url = out.appendingPathComponent(name)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
    print(url.path)
}

/// The wordmark as in the app: SF Pro Rounded, heavy, lowercase, with a full stop.
func wordmark(background: NSColor, ink: NSColor) -> (CGContext, CGSize) -> Void {
    return { ctx, size in
        ctx.setFillColor(background.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        let pointSize = size.height * 0.15
        let base = NSFont.systemFont(ofSize: pointSize, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: pointSize) } ?? base
        let text = NSAttributedString(string: "tact.", attributes: [
            .font: font,
            .foregroundColor: ink,
            .kern: -pointSize * 0.025
        ])
        let line = CTLineCreateWithAttributedString(text)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        // Centered on the letters themselves, a touch above the middle.
        let x = (size.width - bounds.width) / 2 - bounds.minX
        let y = size.height * 0.52 - bounds.height / 2 - bounds.minY
        ctx.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(line, ctx)
    }
}

/// Soft overlapping glows on a dark or light ground.
func field(ground: NSColor, glows: [(x: Double, y: Double, r: Double, color: NSColor)]) -> (CGContext, CGSize) -> Void {
    return { ctx, size in
        ctx.setFillColor(ground.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        for glow in glows {
            let center = CGPoint(x: size.width * glow.x, y: size.height * glow.y)
            let radius = size.width * glow.r
            let colors = [glow.color.cgColor, glow.color.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1])!
            ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        }
        // A whisper of grain so the gradients do not band.
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<Int(size.width * size.height / 900) {
            let p = CGPoint(x: Double.random(in: 0..<size.width, using: &generator), y: Double.random(in: 0..<size.height, using: &generator))
            ctx.setFillColor(NSColor(white: Bool.random() ? 1 : 0, alpha: 0.035).cgColor)
            ctx.fill(CGRect(x: p.x, y: p.y, width: 2, height: 2))
        }
    }
}

let white = wordmark(background: .white, ink: .black)
render("tact-logo-3840x2160.png", width: 3840, height: 2160, draw: white)
render("tact-logo-2560x1440.png", width: 2560, height: 1440, draw: white)
render("tact-logo-5120x2880.png", width: 5120, height: 2880, draw: white)

func rgb(_ hex: UInt32, _ alpha: Double = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

render("field-ember-5120x2880.png", width: 5120, height: 2880, draw: field(ground: rgb(0x120A08), glows: [
    (0.22, 0.30, 0.55, rgb(0xFF5F1A, 0.85)), (0.78, 0.72, 0.5, rgb(0xC2185B, 0.7)), (0.55, 0.15, 0.35, rgb(0xFFB547, 0.5))
]))
render("field-tide-5120x2880.png", width: 5120, height: 2880, draw: field(ground: rgb(0x05090F), glows: [
    (0.75, 0.25, 0.55, rgb(0x00B3A4, 0.75)), (0.2, 0.75, 0.5, rgb(0x2747E6, 0.8)), (0.5, 0.5, 0.3, rgb(0x7CF5D2, 0.35))
]))
render("field-chalk-5120x2880.png", width: 5120, height: 2880, draw: field(ground: rgb(0xECEAE4), glows: [
    (0.3, 0.7, 0.5, rgb(0xC9D6DF, 0.9)), (0.8, 0.3, 0.45, rgb(0xF2D7C9, 0.9))
]))
