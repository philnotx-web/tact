import SwiftUI
import AppKit

// Hand-made icons: real materials (machined metal, paper, leather, clay, wood,
// felt, lacquer) and Tact's own motifs. Each is drawn once on a 100 × 100
// canvas and kept as a picture, so the Dock only scales a bitmap.

// MARK: - Picture cache

@MainActor
enum CraftedIcons {
    private static var cache: [String: NSImage] = [:]

    /// The hand-made picture for an item, in either set. `tint` is the app's own
    /// color; `glyph` Tact's symbol for it, used by apps without a motif of their own.
    static func image(key: String, appIcon: NSImage, tint: CraftColor, glyph: String?, kit: CraftKit = .crafted, now: Date = Date()) -> NSImage {
        let motif = CraftMotif.of(key, hasGlyph: glyph != nil)
        let owner = kit.rawValue + "|" + key + "|"
        let id = owner + motif.stamp(now)
        if let hit = cache[id] { return hit }
        let art = Group {
            switch kit {
            case .crafted: CraftedArt(motif: motif, appIcon: appIcon, tint: tint, glyph: glyph, now: now)
            case .paper: PaperArt(motif: motif, appIcon: appIcon, tint: tint, glyph: glyph, now: now)
            }
        }
        .frame(width: 100, height: 100)
        let renderer = ImageRenderer(content: art)
        renderer.scale = 2.56
        let image = renderer.nsImage ?? appIcon
        if motif.isLive {
            // Yesterday's page and the last minute's hands go.
            cache = cache.filter { !$0.key.hasPrefix(owner) }
        }
        cache[id] = image
        return image
    }

    static func isLive(_ key: String) -> Bool {
        CraftMotif.of(key, hasGlyph: false).isLive
    }
}

/// The two hand-made sets: real materials, or layers of cut paper.
enum CraftKit: String {
    case crafted, paper
}

/// App icons draw themselves lazily and ignore SwiftUI's clipping, so they are
/// drawn into a plain picture first, enlarged by `grow` and cut by `clip`
/// (in a 100 × 100 space).
enum CraftRaster {
    static func picture(_ icon: NSImage, grow: CGFloat = 1, clip: Path? = nil) -> CGImage? {
        let side = 256
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let scale = CGFloat(side) / 100
        if let clip {
            // Core Graphics counts from the bottom; the clip is drawn from the top.
            let flip = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: 0, ty: CGFloat(side))
            context.addPath(clip.applying(flip).cgPath)
            context.clip()
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let grown = CGFloat(side) * grow
        icon.draw(in: NSRect(x: (CGFloat(side) - grown) / 2, y: (CGFloat(side) - grown) / 2, width: grown, height: grown))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}

// MARK: - Motifs

enum CraftMotif: Hashable {
    case settings, mail, plane, code, terminal, launcher, clay, chat, compass, vinyl, music, brick, voxel
    case drawer, box, bin(full: Bool), calendar, clock, notepad, checklist
    /// A lacquered tile in the app's color with its symbol raised from it.
    case lacquer
    /// The app's own picture with a coat of gloss.
    case original

    static func of(_ key: String, hasGlyph: Bool) -> CraftMotif {
        if let motif = exact[key] { return motif }
        for (prefix, motif) in prefixes where key.hasPrefix(prefix) { return motif }
        return hasGlyph ? .lacquer : .original
    }

    /// The calendar turns its page each day, the clock moves each minute.
    var isLive: Bool { self == .calendar || self == .clock }

    func stamp(_ date: Date) -> String {
        switch self {
        case .calendar:
            let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
            return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
        case .clock:
            return String(Int(date.timeIntervalSince1970 / 60))
        default:
            return ""
        }
    }

    private static let exact: [String: CraftMotif] = [
        "com.apple.systempreferences": .settings,
        "com.apple.mail": .mail,
        "com.microsoft.Outlook": .mail,
        "com.readdle.smartemail-Mac": .mail,
        "ru.keepcoder.Telegram": .plane,
        "ph.telegra.Telegraph": .plane,
        "com.apple.dt.Xcode": .code,
        "com.todesktop.230313mzl4w4u92": .code,
        "dev.zed.Zed": .code,
        "com.sublimetext.4": .code,
        "com.panic.Nova": .code,
        "com.apple.Terminal": .terminal,
        "com.googlecode.iterm2": .terminal,
        "dev.warp.Warp-Stable": .terminal,
        "com.mitchellh.ghostty": .terminal,
        "net.kovidgoyal.kitty": .terminal,
        "com.apple.apps.launcher": .launcher,
        "com.apple.launchpad.launcher": .launcher,
        "com.anthropic.claudefordesktop": .clay,
        "com.hnc.Discord": .chat,
        "com.apple.MobileSMS": .chat,
        "com.tinyspeck.slackmacgap": .chat,
        "net.whatsapp.WhatsApp": .chat,
        "org.whispersystems.signal-desktop": .chat,
        "com.brave.Browser": .compass,
        "com.apple.Safari": .compass,
        "com.google.Chrome": .compass,
        "org.mozilla.firefox": .compass,
        "company.thebrowser.Browser": .compass,
        "com.microsoft.edgemac": .compass,
        "fm.last.Scrobbler": .vinyl,
        "com.spotify.client": .vinyl,
        "com.apple.Music": .music,
        "finder": .drawer,
        "com.apple.finder": .drawer,
        "downloads": .box,
        "trash": .bin(full: false),
        "trash.full": .bin(full: true),
        "com.apple.iCal": .calendar,
        "com.apple.clock": .clock,
        "com.apple.Notes": .notepad,
        "com.apple.reminders": .checklist,
        "org.polyfrost.OneClient": .voxel,
        "com.mojang.minecraftlauncher": .voxel,
        "org.prismlauncher.PrismLauncher": .voxel
    ]

    private static let prefixes: [(String, CraftMotif)] = [
        ("com.microsoft.VSCode", .code),
        ("com.roblox", .brick),
        ("com.operasoftware", .compass),
        ("com.brave.Browser", .compass),
        ("com.moonsworth", .voxel)
    ]
}

/// One crafted icon, on the 100 × 100 canvas.
struct CraftedArt: View {
    let motif: CraftMotif
    let appIcon: NSImage
    let tint: CraftColor
    let glyph: String?
    let now: Date

    var body: some View {
        switch motif {
        case .bin(let full):
            CraftBin(full: full)
        case .original:
            CraftTile(gloss: true) { CraftOriginal(icon: appIcon, tint: tint) }
        case .settings:
            CraftTile { CraftSettings() }
        case .mail:
            CraftTile { CraftMail() }
        case .plane:
            CraftTile(gloss: true) { CraftPlane() }
        case .code:
            CraftTile { CraftCode(tint: tint) }
        case .terminal:
            CraftTile { CraftTerminal() }
        case .launcher:
            CraftTile { CraftLauncher() }
        case .clay:
            CraftTile { CraftClay(tint: tint) }
        case .chat:
            CraftTile { CraftChat(tint: tint) }
        case .compass:
            CraftTile { CraftCompass(tint: tint) }
        case .vinyl:
            CraftTile { CraftVinyl(tint: tint) }
        case .music:
            CraftTile(gloss: true) { CraftMusic(tint: tint) }
        case .brick:
            CraftTile { CraftBrick() }
        case .voxel:
            CraftTile { CraftVoxel() }
        case .drawer:
            CraftTile { CraftDrawer() }
        case .box:
            CraftTile { CraftBox() }
        case .calendar:
            CraftTile { CraftCalendar(date: now) }
        case .clock:
            CraftTile { CraftClock(date: now) }
        case .notepad:
            CraftTile { CraftNotepad() }
        case .checklist:
            CraftTile { CraftChecklist() }
        case .lacquer:
            CraftTile(gloss: true) { CraftLacquer(tint: tint, glyph: glyph ?? "app.fill") }
        }
    }
}

// MARK: - Color

/// A plain color for the crafted icons, with lighter and darker shades.
struct CraftColor: Equatable {
    var r: Double, g: Double, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r; self.g = g; self.b = b
    }

    init(hex: UInt32) {
        self.init(Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
    func lighter(_ t: Double) -> CraftColor { CraftColor(r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t) }
    func darker(_ t: Double) -> CraftColor { CraftColor(r * (1 - t), g * (1 - t), b * (1 - t)) }
}

private func hex(_ value: UInt32, _ opacity: Double = 1) -> Color {
    CraftColor(hex: value).color.opacity(opacity)
}

// MARK: - Noise

/// A repeatable random sequence, so every icon is drawn the same each time.
struct CraftRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &* 6364136223846793005 &+ 1442695040888963407
    }

    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
    }
}

enum CraftNoise {
    /// Fine grain, for paper, clay and leather.
    static let grain: CGImage = make(width: 200, height: 200, seed: 11) { random, _, _ in random.next() }

    /// Horizontal streaks, for brushed metal.
    static let streaks: CGImage = {
        var random = CraftRandom(seed: 5)
        var rows: [Double] = []
        var last = 0.5
        for _ in 0..<320 {
            last = last * 0.35 + random.next() * 0.65
            rows.append(last)
        }
        return make(width: 4, height: 320, seed: 3) { random, _, y in rows[y] * 0.9 + random.next() * 0.1 }
    }()

    private static func make(width: Int, height: Int, seed: UInt64, value: (inout CraftRandom, Int, Int) -> Double) -> CGImage {
        var random = CraftRandom(seed: seed)
        var bytes = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                bytes[y * width + x] = UInt8(max(0, min(255, value(&random, x, y) * 255)))
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }
}

extension View {
    fileprivate func craftGrain(_ amount: Double, _ mode: BlendMode = .overlay) -> some View {
        overlay(
            Image(decorative: CraftNoise.grain, scale: 2)
                .resizable(resizingMode: .tile)
                .blendMode(mode)
                .opacity(amount)
        )
    }

    fileprivate func craftStreaks(_ amount: Double) -> some View {
        overlay(
            Image(decorative: CraftNoise.streaks, scale: 1)
                .resizable()
                .blendMode(.overlay)
                .opacity(amount)
        )
    }
}

// MARK: - The tile

/// The rounded tile every crafted icon is made on: a bevel catching the light
/// at the top, a dark lip at the bottom and a soft shadow under it.
struct CraftTile<Content: View>: View {
    var gloss = false
    let content: Content

    init(gloss: Bool = false, @ViewBuilder content: () -> Content) {
        self.gloss = gloss
        self.content = content()
    }

    private let shape = RoundedRectangle(cornerRadius: 22.5, style: .continuous)

    var body: some View {
        content
            .frame(width: 100, height: 100)
            // An overlay, so the wide shine never moves the content.
            .overlay {
                if gloss {
                    CraftGloss()
                }
            }
            .clipShape(shape)
        .overlay(
            shape.strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(0.6), location: 0),
                .init(color: .white.opacity(0.1), location: 0.18),
                .init(color: .clear, location: 0.6),
                .init(color: .black.opacity(0.32), location: 1)
            ], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
        )
        .overlay(shape.strokeBorder(Color.black.opacity(0.3), lineWidth: 0.6))
        .compositingGroup()
        .shadow(color: .black.opacity(0.45), radius: 1.2, y: 1.2)
        .shadow(color: .black.opacity(0.28), radius: 4.5, y: 4)
        .scaleEffect(0.9)
        .offset(y: -2)
    }
}

/// The curved shine over the top half of a glossy tile.
private struct CraftGloss: View {
    var body: some View {
        Ellipse()
            .fill(LinearGradient(colors: [.white.opacity(0.48), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
            .frame(width: 180, height: 104)
            .offset(y: -51)
    }
}

/// A recess's shadow, falling in from its upper edge.
private struct CraftInnerShade<S: Shape>: View {
    let shape: S
    var radius: CGFloat = 2
    var y: CGFloat = 1.5
    var opacity: Double = 0.6

    var body: some View {
        shape.stroke(Color.black.opacity(opacity), lineWidth: radius * 2.5)
            .blur(radius: radius)
            .offset(y: y)
            .clipShape(shape)
    }
}

/// A shape pressed into the material: dark inside, a light edge below.
private struct CraftDeboss<S: Shape>: View {
    let shape: S
    let color: Color
    var depth: CGFloat = 1.4
    var eoFill = false

    var body: some View {
        ZStack {
            shape.fill(Color.white.opacity(0.3), style: FillStyle(eoFill: eoFill))
                .offset(y: depth * 0.55)
            shape.fill(color.shadow(.inner(color: .black.opacity(0.72), radius: depth, x: 0, y: depth)), style: FillStyle(eoFill: eoFill))
        }
    }
}

/// Soft blotches of lighter and darker color, as in lacquer, clay or hide.
private struct CraftMottle: View {
    let tint: CraftColor
    var strength: Double = 0.3
    var seed: UInt64 = 1

    var body: some View {
        Canvas { context, size in
            var random = CraftRandom(seed: seed)
            context.addFilter(.blur(radius: 9))
            for _ in 0..<10 {
                let d = 18 + random.next() * 36
                let rect = CGRect(x: random.next() * size.width - d / 2, y: random.next() * size.height - d / 2, width: d, height: d)
                let shade = random.next() < 0.5 ? tint.lighter(0.4) : tint.darker(0.4)
                context.fill(Path(ellipseIn: rect), with: .color(shade.color.opacity(strength)))
            }
        }
    }
}

// MARK: - Materials

private struct CraftLeather: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            LinearGradient(colors: [tint.lighter(0.14).color, tint.darker(0.3).color], startPoint: .top, endPoint: .bottom)
            CraftMottle(tint: tint, strength: 0.32, seed: 4)
        }
        .craftGrain(0.55, .softLight)
        .craftGrain(0.12, .multiply)
        .overlay(CraftStitching(inset: 6.5, radius: 16))
    }
}

private struct CraftStitching: View {
    var inset: CGFloat
    var radius: CGFloat
    var color: Color = .white.opacity(0.72)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.stroke(Color.black.opacity(0.4), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [3, 2.3]))
                .offset(y: 0.7)
            shape.stroke(color, style: StrokeStyle(lineWidth: 1.1, lineCap: .round, dash: [3, 2.3]))
        }
        .padding(inset)
    }
}

private struct CraftFelt: View {
    let tint: CraftColor

    var body: some View {
        RadialGradient(colors: [tint.lighter(0.12).color, tint.darker(0.34).color], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 4, endRadius: 100)
            .craftGrain(0.7, .softLight)
            .craftGrain(0.18, .multiply)
    }
}

private struct CraftBrushed: View {
    var top: Color = Color(white: 0.9)
    var bottom: Color = Color(white: 0.64)
    var amount: Double = 0.45

    var body: some View {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
            .craftStreaks(amount)
    }
}

private struct CraftWood: View {
    var base = CraftColor(hex: 0x9A6334)
    var seed: UInt64 = 21

    var body: some View {
        Canvas { context, size in
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(Gradient(colors: [base.lighter(0.12).color, base.darker(0.24).color]),
                                      startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height))
            )
            var random = CraftRandom(seed: seed)
            var y: CGFloat = -4
            while y < size.height + 4 {
                let amplitude = 0.8 + random.next() * 2.4
                let frequency = 0.025 + random.next() * 0.05
                let phase = random.next() * 6
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                var x: CGFloat = 0
                while x < size.width {
                    x += 2
                    path.addLine(to: CGPoint(x: x, y: y + sin(x * frequency + phase) * amplitude))
                }
                let dark = random.next() < 0.65
                let shade = dark
                    ? base.darker(0.5).color.opacity(0.16 + random.next() * 0.26)
                    : base.lighter(0.35).color.opacity(0.1 + random.next() * 0.16)
                context.stroke(path, with: .color(shade), lineWidth: 0.4 + random.next() * 1.2)
                y += 1.3 + random.next() * 2.8
            }
        }
        .craftGrain(0.2, .softLight)
    }
}

private struct CraftPaper: View {
    var top: Color = hex(0xFFFEFA)
    var bottom: Color = hex(0xEDE9E0)

    var body: some View {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
            .craftGrain(0.22, .multiply)
    }
}

/// Metal turned on a lathe: light and dark wedges around its middle.
private let machined = AngularGradient(colors: [
    Color(white: 0.97), Color(white: 0.6), Color(white: 0.92), Color(white: 0.55),
    Color(white: 0.97), Color(white: 0.62), Color(white: 0.9), Color(white: 0.56), Color(white: 0.97)
], center: .center)

private let brass = AngularGradient(colors: [
    hex(0xFFF0B8), hex(0xB88A2E), hex(0xFBE7A6), hex(0x8E6420), hex(0xFFF0B8), hex(0xA97B28), hex(0xFBE7A6), hex(0x93671F), hex(0xFFF0B8)
], center: .center)

// MARK: - Shapes

private struct CraftPolygon: Shape {
    /// Corners in unit coordinates.
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, point) in points.enumerated() {
            let p = CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// A gear with its teeth, windows between hub and rim, and a hole in the middle.
private struct CraftGear: Shape {
    var teeth: Int
    var depth: CGFloat = 0.15
    var windows: Int = 5
    var hole: CGFloat = 0.12

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let root = outer * (1 - depth)
        let pitch = 2 * Double.pi / Double(teeth)
        func point(_ radius: CGFloat, _ angle: Double) -> CGPoint {
            CGPoint(x: c.x + radius * cos(angle), y: c.y + radius * sin(angle))
        }
        var path = Path()
        for i in 0..<teeth {
            let a = Double(i) * pitch - .pi / 2
            if i == 0 { path.move(to: point(root, a - pitch * 0.5)) }
            path.addArc(center: c, radius: root, startAngle: .radians(a - pitch * 0.5), endAngle: .radians(a - pitch * 0.24), clockwise: false)
            path.addLine(to: point(outer, a - pitch * 0.15))
            path.addArc(center: c, radius: outer, startAngle: .radians(a - pitch * 0.15), endAngle: .radians(a + pitch * 0.15), clockwise: false)
            path.addLine(to: point(root, a + pitch * 0.24))
            path.addArc(center: c, radius: root, startAngle: .radians(a + pitch * 0.24), endAngle: .radians(a + pitch * 0.5), clockwise: false)
        }
        path.closeSubpath()
        if windows > 0 {
            let rim = root * 0.78, hub = outer * 0.3
            let span = 2 * Double.pi / Double(windows)
            for j in 0..<windows {
                let start = Double(j) * span + span * 0.16 - .pi / 2
                let end = Double(j + 1) * span - span * 0.16 - .pi / 2
                path.move(to: point(rim, start))
                path.addArc(center: c, radius: rim, startAngle: .radians(start), endAngle: .radians(end), clockwise: false)
                path.addLine(to: point(hub, end - 0.08))
                path.addArc(center: c, radius: hub, startAngle: .radians(end - 0.08), endAngle: .radians(start + 0.08), clockwise: true)
                path.closeSubpath()
            }
        }
        if hole > 0 {
            path.addEllipse(in: CGRect(x: c.x - outer * hole, y: c.y - outer * hole, width: outer * hole * 2, height: outer * hole * 2))
        }
        return path
    }
}

/// A four-pointed spark with curved sides.
private struct CraftSpark: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let kx = rect.width * 0.08, ky = rect.height * 0.08
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: c.y), control: CGPoint(x: c.x + kx, y: c.y - ky))
        path.addQuadCurve(to: CGPoint(x: c.x, y: rect.maxY), control: CGPoint(x: c.x + kx, y: c.y + ky))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: c.y), control: CGPoint(x: c.x - kx, y: c.y + ky))
        path.addQuadCurve(to: CGPoint(x: c.x, y: rect.minY), control: CGPoint(x: c.x - kx, y: c.y - ky))
        path.closeSubpath()
        return path
    }
}

/// A speech bubble with its tail at the lower left.
private struct CraftBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let bodyHeight = h * 0.8
        let r = min(w, bodyHeight) * 0.36
        var body = Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: w, height: bodyHeight), cornerRadius: r, style: .continuous)
        var tail = Path()
        tail.move(to: CGPoint(x: rect.minX + w * 0.2, y: rect.minY + bodyHeight - 2))
        tail.addLine(to: CGPoint(x: rect.minX + w * 0.06, y: rect.maxY))
        tail.addQuadCurve(to: CGPoint(x: rect.minX + w * 0.44, y: rect.minY + bodyHeight - 2), control: CGPoint(x: rect.minX + w * 0.3, y: rect.minY + bodyHeight + h * 0.08))
        tail.closeSubpath()
        body = body.union(tail)
        return body
    }
}

/// Two eighth notes joined by a beam.
private struct CraftNote: Shape {
    func path(in rect: CGRect) -> Path {
        func head(_ cx: CGFloat, _ cy: CGFloat) -> Path {
            let oval = Path(ellipseIn: CGRect(x: cx - 13, y: cy - 9.5, width: 26, height: 19))
            let turn = CGAffineTransform(translationX: cx, y: cy).rotated(by: -0.38).translatedBy(x: -cx, y: -cy)
            return oval.applying(turn)
        }
        var note = head(27, 77)
        note = note.union(head(71, 67))
        note = note.union(Path(CGRect(x: 35.5, y: 26, width: 5, height: 50)))
        note = note.union(Path(CGRect(x: 79.5, y: 16, width: 5, height: 50)))
        var beam = Path()
        beam.move(to: CGPoint(x: 35.5, y: 22))
        beam.addLine(to: CGPoint(x: 84.5, y: 11))
        beam.addLine(to: CGPoint(x: 84.5, y: 24))
        beam.addLine(to: CGPoint(x: 35.5, y: 35))
        beam.closeSubpath()
        note = note.union(beam)
        let scale = CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 100, y: rect.height / 100)
        return note.applying(scale)
    }
}

/// An arrow pointing down.
private struct CraftArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var shaft = Path(roundedRect: CGRect(x: rect.minX + w * 0.36, y: rect.minY, width: w * 0.28, height: h * 0.6), cornerRadius: w * 0.04)
        var head = Path()
        head.move(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.48))
        head.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.48))
        head.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        head.closeSubpath()
        shaft = shaft.union(head)
        return shaft
    }
}

/// A line drawn by hand: wavy, never quite straight.
private struct CraftScribble: Shape {
    var seed: UInt64 = 1
    var waves: Double = 5

    func path(in rect: CGRect) -> Path {
        var random = CraftRandom(seed: seed)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        var x = rect.minX
        let phase = random.next() * 3
        while x < rect.maxX {
            x += 1
            let t = Double((x - rect.minX) / rect.width)
            let wobble = sin(t * waves * 2 * .pi + phase) * 0.5 + sin(t * waves * 5.3 * .pi) * 0.22
            path.addLine(to: CGPoint(x: x, y: rect.midY + CGFloat(wobble) * rect.height))
        }
        return path
    }
}

/// A tick made with a pen.
private struct CraftTick: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.55))
        path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY),
                          control: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.minY + rect.height * 0.7))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                          control: CGPoint(x: rect.minX + rect.width * 0.55, y: rect.minY + rect.height * 0.3))
        return path
    }
}

// MARK: - System Settings: a machined gear on a perforated plate

private struct CraftSettings: View {
    var body: some View {
        let plate = RoundedRectangle(cornerRadius: 15, style: .continuous)
        ZStack {
            CraftBrushed()
            ZStack {
                plate.fill(LinearGradient(colors: [Color(white: 0.34), Color(white: 0.18)], startPoint: .top, endPoint: .bottom))
                CraftPerforation(spacing: 5, radius: 1.3)
                CraftInnerShade(shape: plate, radius: 2.5, y: 2, opacity: 0.7)
            }
            .clipShape(plate)
            .overlay(plate.strokeBorder(LinearGradient(colors: [.black.opacity(0.5), .white.opacity(0.55)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .padding(8.5)

            gear(teeth: 9, depth: 0.2, windows: 0, hole: 0.22)
                .frame(width: 38, height: 38)
                .rotationEffect(.degrees(12))
                .position(x: 72, y: 72)
            gear(teeth: 13, depth: 0.15, windows: 5, hole: 0)
                .frame(width: 68, height: 68)
                .rotationEffect(.degrees(4))
                .position(x: 44, y: 44)
            // The hub: a bolt in a collar.
            Circle()
                .fill(machined)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.4), lineWidth: 0.6))
                .frame(width: 18, height: 18)
                .shadow(color: .black.opacity(0.45), radius: 1, y: 1)
                .position(x: 44, y: 44)
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.5), Color(white: 0.14)], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 5))
                .frame(width: 7, height: 7)
                .position(x: 44, y: 44)
        }
    }

    private func gear(teeth: Int, depth: CGFloat, windows: Int, hole: CGFloat) -> some View {
        let shape = CraftGear(teeth: teeth, depth: depth, windows: windows, hole: hole)
        return shape
            .fill(machined
                .shadow(.inner(color: .white.opacity(0.85), radius: 0.4, x: 0, y: 0.7))
                .shadow(.inner(color: .black.opacity(0.35), radius: 1, x: 0, y: -0.9)),
                  style: FillStyle(eoFill: true))
            .overlay(shape.stroke(Color.black.opacity(0.42), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.65), radius: 2.2, x: 0.5, y: 2.6)
    }
}

private struct CraftPerforation: View {
    var spacing: CGFloat
    var radius: CGFloat

    var body: some View {
        Canvas { context, size in
            var row = 0
            var y = spacing * 0.5
            while y < size.height + radius {
                var x = row.isMultiple(of: 2) ? spacing * 0.5 : spacing
                while x < size.width + radius {
                    let hole = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: hole.offsetBy(dx: 0, dy: 0.5)), with: .color(.white.opacity(0.2)))
                    context.fill(Path(ellipseIn: hole), with: .color(.black.opacity(0.82)))
                    x += spacing
                }
                y += spacing * 0.87
                row += 1
            }
        }
    }
}

// MARK: - Mail: an airmail envelope

private struct CraftMail: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [hex(0x8ACBFF), hex(0x1F6FD6)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [.white.opacity(0.35), .clear], center: UnitPoint(x: 0.3, y: 0.15), startRadius: 0, endRadius: 60)
            envelope
                .frame(width: 70, height: 48)
                .rotationEffect(.degrees(-7))
                .shadow(color: .black.opacity(0.35), radius: 2.5, x: 0, y: 3)
                .position(x: 50, y: 52)
        }
        .craftGrain(0.14)
    }

    private var envelope: some View {
        let shape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        return ZStack(alignment: .topLeading) {
            shape.fill(LinearGradient(colors: [hex(0xFFFDF7), hex(0xEDE5D2)], startPoint: .top, endPoint: .bottom))
            CraftAirmail()
            CraftPolygon(points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0.6), CGPoint(x: 1, y: 0)])
                .fill(LinearGradient(colors: [.black.opacity(0.07), .black.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                .overlay(CraftFlapLine().stroke(Color.black.opacity(0.18), lineWidth: 0.8))
                .padding(3.4)
            // Address, in ink.
            VStack(alignment: .leading, spacing: 3.2) {
                Capsule().frame(width: 24, height: 1.3)
                Capsule().frame(width: 30, height: 1.3)
                Capsule().frame(width: 19, height: 1.3)
            }
            .foregroundStyle(hex(0x2D3D66, 0.6))
            .offset(x: 23, y: 31)
            // The postmark and the stamp.
            Circle()
                .stroke(hex(0x3A3A3A, 0.38), lineWidth: 0.8)
                .frame(width: 13, height: 13)
                .offset(x: 41, y: 6)
            stamp
                .offset(x: 51, y: 6)
        }
        .clipShape(shape)
    }

    private var stamp: some View {
        ZStack {
            Rectangle().fill(Color.white)
            Rectangle()
                .fill(LinearGradient(colors: [hex(0xEB5E50), hex(0xB32B22)], startPoint: .top, endPoint: .bottom))
                .padding(1.6)
            Circle()
                .fill(hex(0xFFE7A3))
                .frame(width: 5, height: 5)
                .offset(y: -1.5)
            Rectangle()
                .fill(hex(0x7E1C16, 0.6))
                .frame(width: 9.8, height: 2.5)
                .offset(y: 4)
        }
        .frame(width: 13, height: 16)
        .overlay(Rectangle().strokeBorder(hex(0xF2ECDF), style: StrokeStyle(lineWidth: 1.2, dash: [0.9, 0.9])))
        .shadow(color: .black.opacity(0.25), radius: 0.6, y: 0.5)
    }
}

private struct CraftFlapLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.6))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

/// The red and blue stripes around an airmail envelope.
private struct CraftAirmail: View {
    var width: CGFloat = 3.4

    var body: some View {
        Canvas { context, size in
            var band = Path(CGRect(origin: .zero, size: size))
            band.addRect(CGRect(origin: .zero, size: size).insetBy(dx: width, dy: width))
            context.clip(to: band, style: FillStyle(eoFill: true))
            let colors: [Color] = [hex(0xD8443A), .clear, hex(0x2F5DB0), .clear]
            var index = 0
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                var stripe = Path()
                stripe.move(to: CGPoint(x: x, y: 0))
                stripe.addLine(to: CGPoint(x: x + 4, y: 0))
                stripe.addLine(to: CGPoint(x: x + 4 - size.height, y: size.height))
                stripe.addLine(to: CGPoint(x: x - size.height, y: size.height))
                stripe.closeSubpath()
                context.fill(stripe, with: .color(colors[index % colors.count]))
                x += 4
                index += 1
            }
        }
    }
}

// MARK: - Telegram: a paper plane in the sky

private struct CraftPlane: View {
    private static let clouds: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (22, 84, 42, 16), (48, 92, 50, 18), (84, 82, 40, 16), (74, 18, 30, 9)
    ]

    var body: some View {
        ZStack {
            LinearGradient(colors: [hex(0xA6DEFF), hex(0x47A9EC), hex(0x1C7ACC)], startPoint: .top, endPoint: .bottom)
            ForEach(0..<Self.clouds.count, id: \.self) { i in
                let cloud = Self.clouds[i]
                Ellipse()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: cloud.2, height: cloud.3)
                    .blur(radius: 3.5)
                    .position(x: cloud.0, y: cloud.1)
            }
            // Where it has flown.
            CraftTrail()
                .stroke(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [3.2, 3.4]))
            ZStack {
                CraftPolygon(points: [CGPoint(x: 0.82, y: 0.2), CGPoint(x: 0.4, y: 0.57), CGPoint(x: 0.56, y: 0.82)])
                    .fill(LinearGradient(colors: [hex(0xDCE7F1), hex(0xAFC3D6)], startPoint: .top, endPoint: .bottom))
                CraftPolygon(points: [CGPoint(x: 0.4, y: 0.57), CGPoint(x: 0.45, y: 0.73), CGPoint(x: 0.53, y: 0.645)])
                    .fill(hex(0x8EA6BC))
                CraftPolygon(points: [CGPoint(x: 0.82, y: 0.2), CGPoint(x: 0.13, y: 0.48), CGPoint(x: 0.4, y: 0.57)])
                    .fill(LinearGradient(colors: [.white, hex(0xEEF4FA)], startPoint: .topLeading, endPoint: .bottomTrailing))
                CraftFoldLine()
                    .stroke(Color.white, lineWidth: 0.7)
            }
            .shadow(color: hex(0x0B3D6E, 0.35), radius: 3, x: 2, y: 4)
        }
        .craftGrain(0.1)
    }
}

private struct CraftTrail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.9))
        path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.minY + rect.height * 0.64),
                          control: CGPoint(x: rect.minX + rect.width * 0.1, y: rect.minY + rect.height * 0.6))
        return path
    }
}

private struct CraftFoldLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.82, y: rect.minY + rect.height * 0.2))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.4, y: rect.minY + rect.height * 0.57))
        return path
    }
}

// MARK: - Code editors: a screen of code in an anodized bezel

private struct CraftCode: View {
    let tint: CraftColor

    private static let lines: [(CGFloat, [(CGFloat, UInt32)])] = [
        (0, [(9, 0xC792EA), (14, 0x82AAFF), (5, 0x89DDFF)]),
        (6, [(8, 0xC792EA), (11, 0xF78C6C), (15, 0xC3E88D)]),
        (6, [(13, 0x82AAFF), (5, 0x89DDFF), (10, 0xFFCB6B)]),
        (12, [(19, 0xC3E88D), (8, 0x89DDFF)]),
        (12, [(7, 0xC792EA), (16, 0xF78C6C)]),
        (6, [(5, 0x89DDFF)]),
        (0, [(5, 0x89DDFF)])
    ]

    var body: some View {
        ZStack {
            CraftBrushed(top: tint.lighter(0.25).color, bottom: tint.darker(0.32).color, amount: 0.38)
            CraftScreen(width: 76, height: 66) {
                ZStack(alignment: .topLeading) {
                    LinearGradient(colors: [hex(0x262A3E), hex(0x14161F)], startPoint: .top, endPoint: .bottom)
                    HStack(spacing: 2.6) {
                        Circle().fill(hex(0xFF5F57))
                        Circle().fill(hex(0xFEBC2E))
                        Circle().fill(hex(0x28C840))
                    }
                    .frame(width: 15, height: 3.6)
                    .padding(.top, 5.5)
                    .padding(.leading, 6)
                    VStack(alignment: .leading, spacing: 3.9) {
                        ForEach(0..<Self.lines.count, id: \.self) { i in
                            let line = Self.lines[i]
                            HStack(spacing: 2.2) {
                                ForEach(0..<line.1.count, id: \.self) { j in
                                    Capsule().fill(hex(line.1[j].1)).frame(width: line.1[j].0, height: 3)
                                }
                                if i == Self.lines.count - 1 {
                                    Rectangle().fill(Color.white.opacity(0.9)).frame(width: 1.2, height: 5)
                                }
                            }
                            .padding(.leading, line.0)
                        }
                    }
                    .padding(.top, 16)
                    .padding(.leading, 7)
                }
            }
            .position(x: 50, y: 48)
        }
    }
}

/// A glass screen set into its frame, with a glare across it.
private struct CraftScreen<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            content
            CraftPolygon(points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.62, y: 0), CGPoint(x: 0.22, y: 1), CGPoint(x: 0, y: 1)])
                .fill(LinearGradient(colors: [.white.opacity(0.1), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            CraftInnerShade(shape: shape, radius: 1.6, y: 1.2, opacity: 0.8)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.black.opacity(0.55), .white.opacity(0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

// MARK: - Terminals: a green screen

private struct CraftTerminal: View {
    var body: some View {
        ZStack {
            CraftBrushed(top: hex(0x6A707A), bottom: hex(0x2A2D33), amount: 0.4)
            CraftScreen(width: 76, height: 66) {
                ZStack(alignment: .topLeading) {
                    RadialGradient(colors: [hex(0x10261A), hex(0x050A07)], center: .center, startRadius: 2, endRadius: 50)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("$ tact").foregroundStyle(hex(0x5BF08F))
                        Text("ready.").foregroundStyle(hex(0x5BF08F, 0.55))
                        HStack(spacing: 1) {
                            Text("$").foregroundStyle(hex(0x5BF08F))
                            Rectangle().fill(hex(0x5BF08F)).frame(width: 5, height: 8.5)
                        }
                    }
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .shadow(color: hex(0x3DFF7E, 0.8), radius: 2.5)
                    .padding(.top, 8)
                    .padding(.leading, 7)
                    CraftScanlines()
                }
            }
            .position(x: 50, y: 48)
        }
    }
}

private struct CraftScanlines: View {
    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.6)), with: .color(.black.opacity(0.28)))
                y += 1.6
            }
        }
    }
}

// MARK: - App launcher: candy keys in a tray

private struct CraftLauncher: View {
    private static let colors: [UInt32] = [0xFF5F57, 0xFFBD2E, 0x34C759, 0x5AC8FA, 0x0A84FF, 0xAF52DE, 0xFF2D55, 0xFF9500, 0x30D5C8]

    var body: some View {
        let tray = RoundedRectangle(cornerRadius: 15, style: .continuous)
        ZStack {
            CraftBrushed()
            tray.fill(LinearGradient(colors: [Color(white: 0.55), Color(white: 0.72)], startPoint: .top, endPoint: .bottom))
                .overlay(CraftInnerShade(shape: tray, radius: 2.2, y: 1.8, opacity: 0.55))
                .overlay(tray.strokeBorder(LinearGradient(colors: [.black.opacity(0.35), .white.opacity(0.6)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                .padding(9)
            VStack(spacing: 5.5) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 5.5) {
                        ForEach(0..<3, id: \.self) { column in
                            key(CraftColor(hex: Self.colors[row * 3 + column]))
                        }
                    }
                }
            }
        }
    }

    private func key(_ color: CraftColor) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5.5, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [color.lighter(0.18).color, color.darker(0.18).color], startPoint: .top, endPoint: .bottom))
            .frame(width: 19, height: 19)
            .overlay(alignment: .top) {
                Ellipse()
                    .fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 30, height: 18)
                    .offset(y: -7)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.black.opacity(0.22), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.4), radius: 0.9, y: 1.1)
    }
}

// MARK: - Claude: sparks pressed into clay

private struct CraftClay: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            RadialGradient(colors: [tint.lighter(0.16).color, tint.darker(0.22).color], center: UnitPoint(x: 0.35, y: 0.28), startRadius: 4, endRadius: 96)
            CraftMottle(tint: tint, strength: 0.28, seed: 9)
            CraftDeboss(shape: CraftSpark(), color: tint.darker(0.3).color, depth: 1.7)
                .frame(width: 50, height: 50)
                .position(x: 46, y: 54)
            CraftDeboss(shape: CraftSpark(), color: tint.darker(0.3).color, depth: 1.2)
                .frame(width: 20, height: 20)
                .position(x: 75, y: 27)
            CraftDeboss(shape: Circle(), color: tint.darker(0.3).color, depth: 0.9)
                .frame(width: 6, height: 6)
                .position(x: 76, y: 74)
        }
        .craftGrain(0.6, .softLight)
        .craftGrain(0.14, .multiply)
    }
}

// MARK: - Chat apps: bubbles on stitched leather

private struct CraftChat: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            CraftLeather(tint: tint)
            CraftBubble()
                .fill(tint.lighter(0.5).color
                    .shadow(.inner(color: .white.opacity(0.6), radius: 0.4, x: 0, y: 0.7)))
                .scaleEffect(x: -1, y: 1)
                .frame(width: 42, height: 34)
                .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
                .position(x: 62, y: 38)
            CraftBubble()
                .fill(LinearGradient(colors: [.white, hex(0xE6E3EE)], startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: .white, radius: 0.4, x: 0, y: 0.7))
                    .shadow(.inner(color: .black.opacity(0.2), radius: 0.8, x: 0, y: -0.8)))
                .frame(width: 54, height: 44)
                .shadow(color: .black.opacity(0.45), radius: 2, y: 2.2)
                .position(x: 43, y: 58)
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in
                    CraftDeboss(shape: Circle(), color: tint.color, depth: 0.8)
                        .frame(width: 7, height: 7)
                }
            }
            .position(x: 43, y: 54.5)
        }
    }
}

// MARK: - Browsers: a brass compass on leather

private struct CraftCompass: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            CraftLeather(tint: tint)
            Circle()
                .fill(brass)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.4), lineWidth: 0.6))
                .frame(width: 70, height: 70)
                .shadow(color: .black.opacity(0.55), radius: 2.5, y: 2.8)
                .position(x: 50, y: 50)
            ZStack {
                Circle().fill(RadialGradient(colors: [hex(0xFFFDF5), hex(0xE4D9BF)], center: .center, startRadius: 2, endRadius: 30))
                CraftCompassTicks()
                Text("N")
                    .font(.system(size: 7.5, weight: .bold, design: .serif))
                    .foregroundStyle(hex(0xB3261E))
                    .offset(y: -18.5)
                CraftNeedle()
                    .frame(width: 9, height: 44)
                    .rotationEffect(.degrees(40))
                    .shadow(color: .black.opacity(0.4), radius: 1.2, x: 1, y: 1.6)
                Circle()
                    .fill(brass)
                    .frame(width: 5, height: 5)
                CraftInnerShade(shape: Circle(), radius: 2, y: 1.5, opacity: 0.55)
                // The glass over it.
                Circle()
                    .fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0)], startPoint: .topLeading, endPoint: .center))
            }
            .frame(width: 57, height: 57)
            .clipShape(Circle())
            .position(x: 50, y: 50)
        }
    }
}

private struct CraftCompassTicks: View {
    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width / 2 - 2.5
            for i in 0..<48 {
                let angle = Double(i) / 48 * 2 * .pi
                let major = i % 12 == 0, middle = i % 4 == 0
                let length: CGFloat = major ? 5 : middle ? 3.2 : 1.8
                var tick = Path()
                tick.move(to: CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle)))
                tick.addLine(to: CGPoint(x: c.x + (r - length) * cos(angle), y: c.y + (r - length) * sin(angle)))
                context.stroke(tick, with: .color(hex(0x3A3226, major ? 0.8 : 0.55)), lineWidth: major ? 1 : 0.5)
            }
        }
    }
}

private struct CraftNeedle: View {
    var body: some View {
        ZStack {
            CraftPolygon(points: [CGPoint(x: 0.5, y: 0), CGPoint(x: 0, y: 0.5), CGPoint(x: 0.5, y: 0.5)]).fill(hex(0xF0574A))
            CraftPolygon(points: [CGPoint(x: 0.5, y: 0), CGPoint(x: 1, y: 0.5), CGPoint(x: 0.5, y: 0.5)]).fill(hex(0xB0261C))
            CraftPolygon(points: [CGPoint(x: 0, y: 0.5), CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0.5)]).fill(Color.white)
            CraftPolygon(points: [CGPoint(x: 1, y: 0.5), CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0.5)]).fill(hex(0xB7BCC4))
        }
    }
}

// MARK: - Last.fm, Spotify: a record on felt

private struct CraftVinyl: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            CraftFelt(tint: tint)
            ZStack {
                Circle().fill(Color(white: 0.07))
                CraftGrooves()
                Circle().fill(AngularGradient(colors: [
                    .clear, .white.opacity(0.2), .clear, .clear, .white.opacity(0.14), .clear, .clear
                ], center: .center, angle: .degrees(-20)))
                Circle()
                    .fill(RadialGradient(colors: [tint.lighter(0.25).color, tint.darker(0.1).color], center: .center, startRadius: 0, endRadius: 14))
                    .frame(width: 27, height: 27)
                Circle()
                    .stroke(Color.white.opacity(0.45), lineWidth: 0.5)
                    .frame(width: 19, height: 19)
                Circle().fill(Color(white: 0.1)).frame(width: 3.2, height: 3.2)
            }
            .frame(width: 78, height: 78)
            .shadow(color: .black.opacity(0.55), radius: 3, y: 3)
            .position(x: 45, y: 54)
            // The tonearm, resting on the record.
            Circle()
                .fill(machined)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 0.5))
                .frame(width: 15, height: 15)
                .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1.5)
                .position(x: 83, y: 17)
            CraftTonearm()
                .stroke(LinearGradient(colors: [Color(white: 0.98), Color(white: 0.62)], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .shadow(color: .black.opacity(0.5), radius: 1.2, x: 1, y: 2)
            RoundedRectangle(cornerRadius: 1.5)
                .fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                .frame(width: 6, height: 11)
                .rotationEffect(.degrees(38))
                .shadow(color: .black.opacity(0.5), radius: 1, y: 1.5)
                .position(x: 61, y: 66)
            Circle().fill(Color(white: 0.2)).frame(width: 5, height: 5).position(x: 83, y: 17)
        }
    }
}

private struct CraftGrooves: View {
    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            var r: CGFloat = 16
            var random = CraftRandom(seed: 17)
            while r < size.width / 2 - 1.5 {
                context.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                               with: .color(.white.opacity(0.03 + random.next() * 0.05)), lineWidth: 0.45)
                r += 1.05
            }
        }
    }
}

private struct CraftTonearm: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 83, y: rect.minY + 17))
        path.addLine(to: CGPoint(x: rect.minX + 78, y: rect.minY + 52))
        path.addLine(to: CGPoint(x: rect.minX + 63, y: rect.minY + 64))
        return path
    }
}

// MARK: - Music: a chrome note on lacquer

private struct CraftMusic: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            LinearGradient(colors: [tint.lighter(0.22).color, tint.darker(0.3).color], startPoint: .top, endPoint: .bottom)
            CraftMottle(tint: tint, strength: 0.35, seed: 13)
            CraftNote()
                .fill(LinearGradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: Color(white: 0.86), location: 0.45),
                    .init(color: Color(white: 0.62), location: 0.55),
                    .init(color: Color(white: 0.95), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: .white, radius: 0.4, x: 0, y: 0.7))
                    .shadow(.inner(color: .black.opacity(0.3), radius: 0.8, x: 0, y: -0.8)))
                .frame(width: 58, height: 58)
                .shadow(color: tint.darker(0.6).color.opacity(0.8), radius: 1.6, y: 2)
                .position(x: 49, y: 52)
        }
        .craftGrain(0.16)
    }
}

// MARK: - Roblox: a toy brick

private struct CraftBrick: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [hex(0x434A58), hex(0x1A1D24)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [.white.opacity(0.14), .clear], center: UnitPoint(x: 0.45, y: 0.25), startRadius: 0, endRadius: 60)
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(hex(0x8C1A12))
                    .offset(x: 2.5, y: 4.5)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(LinearGradient(colors: [hex(0xFF6255), hex(0xD52C21)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 0.9))
                VStack(spacing: 8) {
                    HStack(spacing: 8) { stud; stud }
                    HStack(spacing: 8) { stud; stud }
                }
            }
            .frame(width: 54, height: 54)
            .rotationEffect(.degrees(-12))
            .shadow(color: .black.opacity(0.55), radius: 3, y: 4)
            .position(x: 48, y: 49)
        }
        .craftGrain(0.12)
    }

    private var stud: some View {
        ZStack {
            Circle().fill(hex(0x9E2118)).offset(x: 0.6, y: 1.8)
            Circle().fill(LinearGradient(colors: [hex(0xFF8378), hex(0xE0362A)], startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 0.6)
            Ellipse()
                .fill(Color.white.opacity(0.45))
                .frame(width: 7, height: 3.5)
                .offset(x: -1.5, y: -3.6)
                .blur(radius: 0.5)
        }
        .frame(width: 15, height: 15)
    }
}

// MARK: - Minecraft launchers: a block of grass and earth

private struct CraftVoxel: View {
    private static let greens: [UInt32] = [0x5FAE3A, 0x6CC04A, 0x4F9A2F, 0x7FCF55, 0x58A535]
    private static let browns: [UInt32] = [0x8B5A2B, 0x9C6A3A, 0x7A4D24, 0x6B4220, 0x94623A]
    private static let drips = [3, 2, 2, 3, 2, 3, 3, 2]

    var body: some View {
        ZStack {
            Canvas { context, size in
                let n = 8
                let cell = size.width / CGFloat(n)
                var random = CraftRandom(seed: 42)
                for row in 0..<n {
                    for column in 0..<n {
                        let grass = row < Self.drips[column]
                        let value: UInt32
                        if grass {
                            value = Self.greens[Int(random.next() * Double(Self.greens.count)) % Self.greens.count]
                        } else if random.next() < 0.07 {
                            value = 0x8A8A86
                        } else {
                            value = Self.browns[Int(random.next() * Double(Self.browns.count)) % Self.browns.count]
                        }
                        let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell + 0.4, height: cell + 0.4)
                        context.fill(Path(rect), with: .color(hex(value)))
                    }
                }
            }
            LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.2)], startPoint: .top, endPoint: .bottom)
        }
    }
}

// MARK: - Finder: a drawer in a walnut cabinet

private struct CraftDrawer: View {
    var body: some View {
        let front = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            CraftWood(base: CraftColor(hex: 0x8A5530), seed: 21)
            ZStack {
                CraftWood(base: CraftColor(hex: 0x9E6438), seed: 33)
                LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .top, endPoint: .center)
            }
            .clipShape(front)
            .overlay(front.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .black.opacity(0.3)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
            .frame(width: 76, height: 60)
            .shadow(color: .black.opacity(0.55), radius: 1.6, y: 1.6)
            .position(x: 50, y: 54)
            // The label holder, with its card.
            ZStack {
                Rectangle().fill(hex(0xF7F0DD))
                VStack(spacing: 2.5) {
                    Capsule().fill(hex(0x2D2A26, 0.65)).frame(width: 16, height: 1.4)
                    Capsule().fill(hex(0x2D2A26, 0.45)).frame(width: 11, height: 1.2)
                }
            }
            .frame(width: 26, height: 13)
            .overlay(Rectangle().strokeBorder(brass, lineWidth: 1.8))
            .shadow(color: .black.opacity(0.4), radius: 0.8, y: 0.8)
            .position(x: 50, y: 41)
            // The handle.
            ZStack {
                Capsule().fill(brass)
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.6), .clear], startPoint: .top, endPoint: .center)).padding(0.8)
                Capsule().strokeBorder(hex(0x5E4210, 0.6), lineWidth: 0.6)
            }
            .frame(width: 34, height: 7.5)
            .shadow(color: .black.opacity(0.5), radius: 1.4, y: 1.8)
            .position(x: 50, y: 63)
        }
    }
}

// MARK: - Downloads: a cardboard box with a stamp

private struct CraftBox: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [hex(0xDCB073), hex(0xB4864B)], startPoint: .top, endPoint: .bottom)
            CraftFibers()
            // The seam of the flaps and the tape over it.
            Rectangle().fill(Color.black.opacity(0.18)).frame(height: 0.8).position(x: 50, y: 22)
            CraftTape()
                .fill(hex(0xEAD3A0, 0.82))
                .overlay(CraftTape().fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .white.opacity(0.15)], startPoint: .leading, endPoint: .trailing)))
                .frame(width: 20, height: 38)
                .shadow(color: .black.opacity(0.15), radius: 0.6, y: 0.6)
                .position(x: 50, y: 19)
            // The stamp, in ink.
            ZStack {
                Circle().stroke(hex(0x22325C), lineWidth: 2.6).frame(width: 46, height: 46)
                CraftArrow().fill(hex(0x22325C)).frame(width: 24, height: 30)
            }
            .opacity(0.82)
            .blendMode(.multiply)
            .rotationEffect(.degrees(-6))
            .position(x: 50, y: 64)
        }
        .craftGrain(0.45, .softLight)
        .craftGrain(0.12, .multiply)
    }
}

private struct CraftFibers: View {
    var body: some View {
        Canvas { context, size in
            var random = CraftRandom(seed: 77)
            for _ in 0..<140 {
                let x = random.next() * size.width, y = random.next() * size.height
                let length = 2 + random.next() * 5
                let angle = random.next() * .pi
                var fiber = Path()
                fiber.move(to: CGPoint(x: x, y: y))
                fiber.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
                let shade: Color = random.next() < 0.6 ? .black.opacity(0.1) : .white.opacity(0.16)
                context.stroke(fiber, with: .color(shade), lineWidth: 0.4)
            }
        }
    }
}

/// Packing tape with a torn end.
private struct CraftTape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 2))
        let teeth = 6
        for i in 0..<teeth {
            let x0 = rect.maxX - rect.width * CGFloat(i) / CGFloat(teeth)
            let x1 = rect.maxX - rect.width * (CGFloat(i) + 0.5) / CGFloat(teeth)
            let x2 = rect.maxX - rect.width * CGFloat(i + 1) / CGFloat(teeth)
            _ = x0
            path.addLine(to: CGPoint(x: x1, y: rect.maxY))
            path.addLine(to: CGPoint(x: x2, y: rect.maxY - 2))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Trash: a wire mesh bin

private struct CraftBin: View {
    let full: Bool

    var body: some View {
        ZStack {
            Ellipse()
                .fill(Color.black.opacity(0.4))
                .frame(width: 58, height: 9)
                .blur(radius: 3)
                .position(x: 50, y: 92)
            ZStack {
                CraftBinBody().fill(LinearGradient(colors: [Color(white: 0.95, opacity: 0.5), Color(white: 0.7, opacity: 0.42)], startPoint: .leading, endPoint: .trailing))
                CraftMesh().clipShape(CraftBinBody())
                CraftBinBody().fill(LinearGradient(colors: [.black.opacity(0.18), .clear, .black.opacity(0.22)], startPoint: .leading, endPoint: .trailing))
                CraftBinBody().stroke(Color(white: 0.3, opacity: 0.7), lineWidth: 0.7)
                // The band at the foot.
                CraftBinBody()
                    .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.55), Color(white: 0.85)], startPoint: .top, endPoint: .bottom))
                    .mask(alignment: .bottom) { Rectangle().frame(height: 9) }
            }
            // Inside, seen over the rim.
            Ellipse()
                .fill(LinearGradient(colors: [Color(white: 0.12), Color(white: 0.38)], startPoint: .top, endPoint: .bottom))
                .frame(width: 66, height: 15)
                .position(x: 50, y: 17)
            if full {
                paper(16, x: 41, y: 13, seed: 1)
                paper(18, x: 58, y: 11, seed: 2)
                paper(14, x: 50, y: 7, seed: 3)
            }
            Ellipse()
                .stroke(LinearGradient(colors: [Color(white: 1), Color(white: 0.55), Color(white: 0.92)], startPoint: .leading, endPoint: .trailing), lineWidth: 2.8)
                .frame(width: 66, height: 15)
                .shadow(color: .black.opacity(0.3), radius: 0.8, y: 1)
                .position(x: 50, y: 17)
        }
    }

    private func paper(_ size: CGFloat, x: CGFloat, y: CGFloat, seed: UInt64) -> some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [.white, Color(white: 0.82)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.6))
            CraftScribble(seed: seed, waves: 1.5)
                .stroke(Color(white: 0.6), lineWidth: 0.6)
                .frame(width: size * 0.7, height: size * 0.3)
                .rotationEffect(.degrees(Double(seed) * 50))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 0.8, y: 0.8)
        .position(x: x, y: y)
    }
}

private struct CraftBinBody: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 17, y: rect.minY + 17))
        path.addLine(to: CGPoint(x: rect.minX + 83, y: rect.minY + 17))
        path.addLine(to: CGPoint(x: rect.minX + 75, y: rect.minY + 87))
        path.addQuadCurve(to: CGPoint(x: rect.minX + 25, y: rect.minY + 87), control: CGPoint(x: rect.minX + 50, y: rect.minY + 93))
        path.closeSubpath()
        return path
    }
}

private struct CraftMesh: View {
    var body: some View {
        Canvas { context, size in
            let wire = Color(white: 0.42, opacity: 0.6)
            for i in 0...18 {
                let t = CGFloat(i) / 18
                var line = Path()
                line.move(to: CGPoint(x: 17 + 66 * t, y: 17))
                line.addLine(to: CGPoint(x: 25 + 50 * t, y: 90))
                context.stroke(line, with: .color(wire), lineWidth: 0.7)
            }
            var y: CGFloat = 23
            while y < 88 {
                let t = (y - 17) / 70
                let left = 17 + 8 * t, right = 83 - 8 * t
                var ring = Path()
                ring.move(to: CGPoint(x: left, y: y))
                ring.addQuadCurve(to: CGPoint(x: right, y: y), control: CGPoint(x: 50, y: y + 4))
                context.stroke(ring, with: .color(wire), lineWidth: 0.7)
                context.stroke(ring.offsetBy(dx: 0, dy: 0.6), with: .color(.white.opacity(0.4)), lineWidth: 0.4)
                y += 5.5
            }
        }
    }
}

// MARK: - Calendar: today's page under a stitched leather band

private struct CraftCalendar: View {
    let date: Date

    var body: some View {
        let weekday = date.formatted(.dateTime.weekday(.wide)).uppercased()
        let day = Calendar.current.component(.day, from: date)
        ZStack(alignment: .top) {
            CraftPaper()
            // Pages below this one.
            VStack(spacing: 1.6) {
                ForEach(0..<3, id: \.self) { _ in
                    Rectangle().fill(Color.black.opacity(0.1)).frame(height: 0.5)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 3)
            ZStack {
                LinearGradient(colors: [hex(0xE7473B), hex(0xAD2219)], startPoint: .top, endPoint: .bottom)
                    .craftGrain(0.5, .softLight)
                Rectangle()
                    .stroke(Color.white.opacity(0.65), style: StrokeStyle(lineWidth: 0.9, dash: [2.6, 1.8]))
                    .frame(height: 0.9)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 3.5)
                Text(weekday)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 0, y: -0.7)
                    .padding(.horizontal, 10)
                    .offset(y: 1)
            }
            .frame(height: 28)
            .shadow(color: .black.opacity(0.3), radius: 1.2, y: 1.2)
            Text("\(day)")
                .font(.system(size: 54, weight: .semibold))
                .foregroundStyle(hex(0x2B2B2E))
                .shadow(color: .white, radius: 0, y: 1)
                .padding(.top, 29)
        }
    }
}

// MARK: - Clock: the time, on a dial

private struct CraftClock: View {
    let date: Date

    var body: some View {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minute = Double(parts.minute ?? 0)
        let hour = Double((parts.hour ?? 0) % 12) + minute / 60
        ZStack {
            CraftBrushed(top: hex(0x5B6068), bottom: hex(0x24272C), amount: 0.35)
            Circle()
                .fill(machined)
                .frame(width: 80, height: 80)
                .shadow(color: .black.opacity(0.55), radius: 2.4, y: 2.6)
            ZStack {
                Circle().fill(RadialGradient(colors: [.white, hex(0xE9E9EC)], center: .center, startRadius: 2, endRadius: 36))
                CraftDialTicks()
                hand(width: 4.2, length: 19, angle: hour * 30, color: hex(0x1C1C1E))
                hand(width: 3, length: 28, angle: minute * 6, color: hex(0x1C1C1E))
                Circle().fill(hex(0xE5372C)).frame(width: 5, height: 5)
                CraftInnerShade(shape: Circle(), radius: 2, y: 1.6, opacity: 0.5)
                Circle()
                    .fill(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center))
                    .scaleEffect(x: 0.9, y: 0.6, anchor: .top)
            }
            .frame(width: 68, height: 68)
            .clipShape(Circle())
        }
    }

    private func hand(width: CGFloat, length: CGFloat, angle: Double, color: Color) -> some View {
        Capsule()
            .fill(color)
            .frame(width: width, height: length + width)
            .offset(y: -length / 2 + width / 2)
            .rotationEffect(.degrees(angle))
            .shadow(color: .black.opacity(0.35), radius: 1, x: 0.6, y: 1.4)
    }
}

private struct CraftDialTicks: View {
    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width / 2 - 3
            for i in 0..<60 {
                let angle = Double(i) / 60 * 2 * .pi
                let hour = i % 5 == 0
                let length: CGFloat = hour ? 5.5 : 2
                var tick = Path()
                tick.move(to: CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle)))
                tick.addLine(to: CGPoint(x: c.x + (r - length) * cos(angle), y: c.y + (r - length) * sin(angle)))
                context.stroke(tick, with: .color(hex(0x1C1C1E, hour ? 0.85 : 0.4)), lineWidth: hour ? 1.6 : 0.6)
            }
        }
    }
}

// MARK: - Notes: a legal pad

private struct CraftNotepad: View {
    var body: some View {
        ZStack(alignment: .top) {
            CraftPaper(top: hex(0xFFF5AE), bottom: hex(0xF3DE79))
            Canvas { context, size in
                var y: CGFloat = 34
                while y < size.height {
                    context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.6)), with: .color(hex(0x6B9AC4, 0.55)))
                    y += 8.5
                }
                context.fill(Path(CGRect(x: 19, y: 22, width: 0.7, height: size.height)), with: .color(hex(0xD9534F, 0.7)))
                context.fill(Path(CGRect(x: 21, y: 22, width: 0.7, height: size.height)), with: .color(hex(0xD9534F, 0.7)))
            }
            VStack(alignment: .leading, spacing: 4.4) {
                CraftScribble(seed: 3, waves: 7).stroke(hex(0x233A8C, 0.85), style: StrokeStyle(lineWidth: 1.3, lineCap: .round)).frame(width: 52, height: 4)
                CraftScribble(seed: 5, waves: 6).stroke(hex(0x233A8C, 0.85), style: StrokeStyle(lineWidth: 1.3, lineCap: .round)).frame(width: 60, height: 4)
                CraftScribble(seed: 8, waves: 4).stroke(hex(0x233A8C, 0.85), style: StrokeStyle(lineWidth: 1.3, lineCap: .round)).frame(width: 34, height: 4)
            }
            .padding(.top, 29)
            .padding(.leading, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The binding across the top.
            ZStack {
                LinearGradient(colors: [hex(0x5A3A26), hex(0x2E1D12)], startPoint: .top, endPoint: .bottom)
                    .craftGrain(0.5, .softLight)
                Rectangle()
                    .stroke(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 0.8, dash: [2.4, 1.8]))
                    .frame(height: 0.8)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 3)
            }
            .frame(height: 21)
            .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1.5)
        }
    }
}

// MARK: - Reminders: an index card pinned to cork

private struct CraftChecklist: View {
    private static let inks: [UInt32] = [0x2E7D32, 0xC62828, 0x1565C0]

    var body: some View {
        ZStack {
            LinearGradient(colors: [hex(0xCFA06A), hex(0xA97646)], startPoint: .top, endPoint: .bottom)
            CraftCork()
            ZStack(alignment: .topLeading) {
                CraftPaper()
                Rectangle().fill(hex(0xE5484D, 0.75)).frame(height: 0.9).offset(y: 13)
                VStack(alignment: .leading, spacing: 7.5) {
                    ForEach(0..<3, id: \.self) { i in
                        HStack(spacing: 5) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 1.2).strokeBorder(Color(white: 0.45), lineWidth: 0.8)
                                CraftTick()
                                    .stroke(hex(Self.inks[i]), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                                    .frame(width: 8.5, height: 8)
                                    .offset(x: 1.5, y: -1.5)
                            }
                            .frame(width: 7, height: 7)
                            CraftScribble(seed: UInt64(i + 11), waves: 4)
                                .stroke(hex(0x2A2A2E, 0.75), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                                .frame(width: [30, 24, 34][i], height: 3)
                        }
                    }
                }
                .offset(x: 8, y: 20)
            }
            .frame(width: 66, height: 58)
            .rotationEffect(.degrees(-4))
            .shadow(color: .black.opacity(0.4), radius: 2, y: 2.4)
            .position(x: 50, y: 57)
            // The pin.
            ZStack {
                Circle().fill(Color.black.opacity(0.35)).blur(radius: 1.2).offset(x: 2, y: 3)
                Circle().fill(RadialGradient(colors: [hex(0xFF6B5E), hex(0xB71C1C)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 8))
                Ellipse().fill(Color.white.opacity(0.6)).frame(width: 4.5, height: 2.6).offset(x: -1.8, y: -2.6).blur(radius: 0.4)
            }
            .frame(width: 13, height: 13)
            .position(x: 49, y: 27)
        }
    }
}

private struct CraftCork: View {
    var body: some View {
        Canvas { context, size in
            var random = CraftRandom(seed: 5)
            for _ in 0..<320 {
                let d = 0.6 + random.next() * 1.8
                let rect = CGRect(x: random.next() * size.width, y: random.next() * size.height, width: d, height: d * (0.6 + random.next() * 0.6))
                let shade: Color = random.next() < 0.6 ? hex(0x5A3518, 0.4) : hex(0xF4D9A8, 0.35)
                context.fill(Path(ellipseIn: rect), with: .color(shade))
            }
        }
        .craftGrain(0.3, .softLight)
    }
}

// MARK: - Any other app with a symbol: lacquer

private struct CraftLacquer: View {
    let tint: CraftColor
    let glyph: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [tint.lighter(0.22).color, tint.darker(0.28).color], startPoint: .top, endPoint: .bottom)
            CraftMottle(tint: tint, strength: 0.3, seed: 2)
            Image(systemName: glyph)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.84)], startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: .white, radius: 0.3, x: 0, y: 0.6)))
                .shadow(color: tint.darker(0.6).color.opacity(0.75), radius: 1.3, y: 1.6)
        }
        .craftGrain(0.16)
    }
}

// MARK: - Any other app: its own picture, set into a glossy tile

private struct CraftOriginal: View {
    let icon: NSImage
    let tint: CraftColor

    /// The icon enlarged and cut to the tile.
    private var picture: Image {
        let tile = RoundedRectangle(cornerRadius: 22.5, style: .continuous).path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        guard let cgImage = CraftRaster.picture(icon, grow: 1.25, clip: tile) else { return Image(nsImage: icon) }
        return Image(decorative: cgImage, scale: 1)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [tint.lighter(0.2).color, tint.darker(0.3).color], startPoint: .top, endPoint: .bottom)
            // Today's icons sit inside a margin; their body fills the tile here.
            picture
                .resizable()
                .interpolation(.high)
        }
    }
}
