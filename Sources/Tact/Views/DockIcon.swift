import SwiftUI
import AppKit

/// An item's icon in the Dock's look: the app's own picture (in color, grey or
/// tinted, or backlit on a tile in its color) or Tact's own symbol for it.
struct DockIcon: View {
    let image: NSImage
    /// A bundle id, or "finder", "trash", "trash.full", "downloads".
    let key: String
    let name: String
    let size: CGFloat
    /// Under the pointer, and while the app starts: icons with a body turn.
    var active = false
    var launching = false

    @Environment(\.tactStyle) private var style

    var body: some View {
        switch style.iconStyle {
        case .color, .mono, .tinted:
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .iconTreatment(style)
                .frame(width: size, height: size)
        case .symbols:
            symbolTile(RoundedRectangle(cornerRadius: style.radius(size * 0.26), style: .continuous))
        case .round:
            symbolTile(Circle())
        case .line:
            glyph(size * 0.62, weight: .regular)
                .foregroundStyle(IconPalette.color(for: key, image: image).lighter(by: 0.1).color.gradient)
                .frame(width: size, height: size)
        case .backlit:
            let color = IconPalette.color(for: key, image: image)
            let shape = RoundedRectangle(cornerRadius: style.radius(size * 0.24), style: .continuous)
            ZStack {
                shape.fill(LinearGradient(
                    colors: [color.lighter(by: 0.18).color, color.darker(by: 0.25).color],
                    startPoint: .top, endPoint: .bottom
                ))
                // The shine across the top, like lit glass.
                shape.fill(LinearGradient(
                    colors: [Color.white.opacity(0.38), Color.white.opacity(0.04)],
                    startPoint: .top, endPoint: .center
                ))
                .padding(1)
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size * 0.74, height: size * 0.74)
                    .shadow(color: .black.opacity(0.35), radius: size * 0.04, y: size * 0.02)
            }
            .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75))
            .frame(width: size, height: size)
        case .crafted:
            CraftedDockIcon(image: image, key: key, size: size, kit: .crafted)
        case .papercut:
            CraftedDockIcon(image: image, key: key, size: size, kit: .paper)
        case .sculpted:
            SculptDockIcon(image: image, key: key, size: size, active: active, launching: launching)
        }
    }

    private func symbolTile<S: Shape>(_ shape: S) -> some View {
        let color = IconPalette.color(for: key, image: image)
        return ZStack {
            shape.fill(LinearGradient(
                colors: [color.lighter(by: 0.12).color, color.darker(by: 0.18).color],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            glyph(size * 0.46, weight: .semibold)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.18), radius: size * 0.02, y: size * 0.015)
        }
        .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 0.75))
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func glyph(_ points: CGFloat, weight: Font.Weight) -> some View {
        if let symbol = IconGlyphs.symbol(for: key) {
            Image(systemName: symbol)
                .font(.system(size: points, weight: weight))
        } else {
            // Apps without a symbol of their own get their initial.
            Text(String(name.prefix(1)).uppercased())
                .font(.system(size: points * 1.08, weight: weight == .regular ? .medium : .heavy, design: .rounded))
        }
    }
}

/// A hand-made icon, from either set; the clock and the calendar keep up with
/// the time.
private struct CraftedDockIcon: View {
    let image: NSImage
    let key: String
    let size: CGFloat
    let kit: CraftKit

    var body: some View {
        if CraftedIcons.isLive(key) {
            TimelineView(.everyMinute) { context in
                picture(context.date)
            }
        } else {
            picture(Date())
        }
    }

    private func picture(_ date: Date) -> some View {
        let tint = IconPalette.color(for: key, image: image)
        let crafted = CraftedIcons.image(
            key: key, appIcon: image, tint: CraftColor(tint.r, tint.g, tint.b),
            glyph: IconGlyphs.symbol(for: key), kit: kit, now: date
        )
        return Image(nsImage: crafted)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// Tact's own symbol for well-known apps.
enum IconGlyphs {
    static func symbol(for key: String) -> String? {
        if let symbol = table[key] { return symbol }
        if key.hasPrefix("com.microsoft.VSCode") { return "chevron.left.forwardslash.chevron.right" }
        if key.hasPrefix("com.roblox") { return "cube.fill" }
        return nil
    }

    private static let table: [String: String] = [
        "finder": "face.smiling.inverse",
        "com.apple.finder": "face.smiling.inverse",
        "trash": "trash",
        "trash.full": "trash.fill",
        "downloads": "arrow.down.circle.fill",
        "com.apple.systempreferences": "gearshape.fill",
        "com.apple.Safari": "safari.fill",
        "com.apple.mail": "envelope.fill",
        "com.apple.MobileSMS": "message.fill",
        "com.apple.Music": "music.note",
        "com.apple.Photos": "camera.macro",
        "com.apple.iCal": "calendar",
        "com.apple.Notes": "note.text",
        "com.apple.reminders": "checklist",
        "com.apple.Maps": "map.fill",
        "com.apple.FaceTime": "video.fill",
        "com.apple.Terminal": "terminal.fill",
        "com.apple.TextEdit": "doc.text.fill",
        "com.apple.AppStore": "bag.fill",
        "com.apple.Preview": "eye.fill",
        "com.apple.podcasts": "antenna.radiowaves.left.and.right",
        "com.apple.TV": "tv.fill",
        "com.apple.ActivityMonitor": "waveform.path.ecg",
        "com.apple.Passwords": "key.fill",
        "com.apple.launchpad.launcher": "square.grid.3x3.fill",
        "com.apple.apps.launcher": "square.grid.3x3.fill",
        "com.apple.Home": "house.fill",
        "com.apple.weather": "cloud.sun.fill",
        "com.apple.calculator": "plus.forwardslash.minus",
        "com.apple.dt.Xcode": "hammer.fill",
        "com.apple.iWork.Pages": "doc.richtext.fill",
        "com.apple.iWork.Numbers": "chart.bar.fill",
        "com.apple.iWork.Keynote": "play.rectangle.fill",
        "com.apple.garageband10": "guitars.fill",
        "com.apple.iMovieApp": "film.fill",
        "com.apple.VoiceMemos": "waveform",
        "com.apple.Stocks": "chart.line.uptrend.xyaxis",
        "com.apple.news": "newspaper.fill",
        "com.apple.freeform": "scribble.variable",
        "com.apple.shortcuts": "square.on.square.squareshape.controlhandles",
        "com.apple.clock": "clock.fill",
        "com.apple.iBooksX": "book.fill",
        "com.apple.QuickTimePlayerX": "play.fill",
        "com.apple.ScreenSharing": "rectangle.on.rectangle",
        "com.brave.Browser": "shield.lefthalf.filled",
        "com.google.Chrome": "globe",
        "org.mozilla.firefox": "flame.fill",
        "com.operasoftware.OperaGX": "circle.circle",
        "com.hnc.Discord": "gamecontroller.fill",
        "ru.keepcoder.Telegram": "paperplane.fill",
        "net.whatsapp.WhatsApp": "phone.fill",
        "com.spotify.client": "waveform",
        "com.anthropic.claudefordesktop": "sparkle",
        "com.openai.chat": "bubble.left.and.text.bubble.right.fill",
        "com.tinyspeck.slackmacgap": "number",
        "us.zoom.xos": "video.fill",
        "com.valvesoftware.steam": "gamecontroller",
        "com.blackmagic-design.DaVinciResolve": "film.stack.fill",
        "com.obsproject.obs-studio": "record.circle",
        "com.figma.Desktop": "pencil.and.outline",
        "com.microsoft.Word": "w.square.fill",
        "com.microsoft.Excel": "tablecells.fill",
        "com.microsoft.Powerpoint": "rectangle.on.rectangle.angled.fill",
        "com.adobe.Reader": "doc.fill",
        "fm.last.Scrobbler": "music.quarternote.3",
        "com.parallels.desktop.console": "pause.rectangle.fill",
        "org.gimp.gimp-2.10": "paintbrush.fill",
        "com.daisydiskapp.DaisyDiskStandAlone": "chart.pie.fill",
        "com.bjango.istatmenus": "gauge.with.dots.needle.67percent",
        "com.ledger.live": "lock.shield.fill",
        "exodus": "bitcoinsign.circle.fill"
    ]
}

/// Each app's own color, taken from its icon: the most colorful part, so a tile
/// or a line icon looks like it belongs to the app.
@MainActor
enum IconPalette {
    private static var cache: [String: RGBA] = [:]

    private static let fixed: [String: RGBA] = [
        "finder": RGBA(hex: 0x2E8BF0),
        "com.apple.finder": RGBA(hex: 0x2E8BF0),
        "trash": RGBA(hex: 0x8E8E93),
        "trash.full": RGBA(hex: 0x8E8E93),
        "downloads": RGBA(hex: 0x3B82F6)
    ]

    static func color(for key: String, image: NSImage) -> RGBA {
        if let fixed = fixed[key] { return fixed }
        if let cached = cache[key] { return cached }
        let color = measure(image)
        cache[key] = color
        return color
    }

    private static func measure(_ image: NSImage) -> RGBA {
        let side = 24
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return RGBA(hex: 0x6B7280)
        }
        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return RGBA(hex: 0x6B7280) }
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)

        var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0
        var plainRed = 0.0, plainGreen = 0.0, plainBlue = 0.0, plainCount = 0.0
        for i in 0..<(side * side) {
            let alpha = Double(pixels[i * 4 + 3]) / 255
            guard alpha > 0.6 else { continue }
            let r = Double(pixels[i * 4]) / 255 / alpha
            let g = Double(pixels[i * 4 + 1]) / 255 / alpha
            let b = Double(pixels[i * 4 + 2]) / 255 / alpha
            plainRed += r; plainGreen += g; plainBlue += b; plainCount += 1
            let maxC = max(r, g, b), minC = min(r, g, b)
            let saturation = maxC > 0 ? (maxC - minC) / maxC : 0
            // Colorful, not too dark pixels count most.
            let w = pow(saturation, 2) * min(1, maxC * 1.4)
            red += r * w; green += g * w; blue += b * w; weight += w
        }
        var color: RGBA
        if weight > 0.6 {
            color = RGBA(red / weight, green / weight, blue / weight)
        } else if plainCount > 0 {
            color = RGBA(plainRed / plainCount, plainGreen / plainCount, plainBlue / plainCount)
        } else {
            color = RGBA(hex: 0x6B7280)
        }
        return color.readableForWhite()
    }
}

extension RGBA {
    func lighter(by amount: Double) -> RGBA {
        RGBA(r + (1 - r) * amount, g + (1 - g) * amount, b + (1 - b) * amount, a)
    }

    func darker(by amount: Double) -> RGBA {
        RGBA(r * (1 - amount), g * (1 - amount), b * (1 - amount), a)
    }

    /// Dark enough that a white symbol on it stays readable, bright enough to be a color.
    func readableForWhite() -> RGBA {
        var color = self
        var steps = 0
        while color.luminance > 0.42 && steps < 12 {
            color = color.darker(by: 0.08)
            steps += 1
        }
        if color.luminance < 0.03 { color = color.lighter(by: 0.12) }
        return color
    }
}

/// The light under a running app, in the Dock's look.
struct RunningIndicator: View {
    let size: CGFloat
    @Environment(\.tactStyle) private var style

    var body: some View {
        switch style.indicator {
        case .dot:
            Circle()
                .fill(Color.primary.opacity(0.75))
                .frame(width: 4, height: 4)
        case .line:
            Capsule()
                .fill(style.accentTint)
                .frame(width: size * 0.42, height: 3)
        case .glow:
            Circle()
                .fill(Color.white)
                .frame(width: 4.5, height: 4.5)
                .shadow(color: style.accentTint, radius: 3)
                .shadow(color: style.accentTint.opacity(0.8), radius: 6)
        case .bead:
            // A small pearl in the highlight color.
            Circle()
                .fill(style.accentTint
                    .shadow(.inner(color: .white.opacity(0.75), radius: 1.2, x: -0.8, y: 1.1))
                    .shadow(.inner(color: .black.opacity(0.35), radius: 1.2, x: 0.6, y: -1)))
                .frame(width: 6, height: 6)
                .shadow(color: .black.opacity(0.35), radius: 1, y: 0.8)
                .offset(y: -1.5)
        case .none:
            EmptyView()
        }
    }
}

/// The shelf the icons stand on: a slab of glass seen from a little above,
/// narrower at the back.
struct ShelfPlatform: Shape {
    func path(in rect: CGRect) -> Path {
        let inset = rect.height * 0.9
        let radius = min(6, rect.height * 0.2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius * 0.4, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - radius * 1.4, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + radius * 1.4, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius * 0.4, y: rect.maxY - radius), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The polished floor of the stage: the Dock's own surface, lit at the back
/// and catching the light along its edge.
struct StageBackdrop: View {
    let style: ResolvedStyle
    let radius: CGFloat
    let appearance: AppearanceMode

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Color.clear
            .tactSurface(style, radius: radius, appearance: appearance)
            .overlay {
                shape.fill(LinearGradient(stops: [
                    .init(color: .white.opacity(0.1), location: 0),
                    .init(color: .white.opacity(0.02), location: 0.5),
                    .init(color: .black.opacity(0.14), location: 1)
                ], startPoint: .top, endPoint: .bottom))
            }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(LinearGradient(colors: [.clear, .white.opacity(0.4), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 1)
                    .padding(.horizontal, radius * 0.5)
            }
    }
}

/// The glass shelf, with a bright front edge.
struct ShelfBackdrop: View {
    let style: ResolvedStyle
    let height: CGFloat
    let appearance: AppearanceMode

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
                .tactSurface(style, radius: 6, appearance: appearance, elevated: false)
                .clipShape(ShelfPlatform())
            ShelfPlatform()
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.32), Color.white.opacity(0.08)],
                    startPoint: .top, endPoint: .bottom
                ))
            ShelfPlatform()
                .stroke(Color.white.opacity(0.45 * style.borderOpacity / 0.5 + 0.1), lineWidth: 0.75)
            // The front edge catches the light.
            Rectangle()
                .fill(Color.white.opacity(0.5))
                .frame(height: 1)
                .padding(.horizontal, 6)
        }
        .frame(height: height)
        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
    }
}
