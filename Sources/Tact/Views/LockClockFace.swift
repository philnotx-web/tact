import SwiftUI
import AppKit

/// The clock itself: date above, the time, an optional line below. Used on the desktop
/// and, scaled down, in the Studio's preview.
struct LockClockFace: View {
    let settings: LockClockSettings
    let date: Date
    /// Where the clock is on screen, for the glass and the subject in front.
    var rect: NSRect?
    var layer: DesktopBackdrop.Layer?
    /// The colour of Vibrant, taken from the wallpaper.
    var vibrant: Color = .white
    var info: String?
    /// Textures rest while Tact saves power.
    @ObservedObject var power = PowerState.shared

    private var timeFont: Font { Font(settings.timeFont) }
    private var lineFont: Font { Font(settings.lineFont) }

    /// One layout for every layer, so they line up. A nil style leaves that part out (but keeps its room).
    private func layout(time timeStyle: AnyShapeStyle?, lines lineStyle: AnyShapeStyle?) -> some View {
        let size = settings.layoutSize
        return VStack(alignment: settings.alignment.horizontal, spacing: 0) {
            if let line = settings.date.text(date) {
                Text(line)
                    .font(lineFont)
                    .foregroundStyle(lineStyle ?? AnyShapeStyle(Color.clear))
            }
            Text(settings.time(date))
                .font(timeFont)
                .monospacedDigit()
                .foregroundStyle(timeStyle ?? AnyShapeStyle(Color.clear))
            if settings.info != .none {
                HStack(spacing: settings.lineSize * 0.35) {
                    Image(systemName: settings.info.symbol)
                    Text(info ?? " ")
                }
                .font(lineFont)
                .foregroundStyle(lineStyle ?? AnyShapeStyle(Color.clear))
                .padding(.top, settings.lineSize * 0.4)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(settings.padding)
        .frame(width: size.width, height: size.height, alignment: settings.alignment.frame)
    }

    var body: some View {
        let size = CGFloat(settings.size)
        ZStack {
            switch settings.finish {
            case .glass:
                if let rect, let layer {
                    ScreenAligned(image: layer.frost, screen: layer.frame, rect: rect)
                        .scaleEffect(1.05)
                        .mask { layout(time: AnyShapeStyle(Color.white), lines: nil) }
                }
                layout(time: AnyShapeStyle(
                    LinearGradient(colors: [Color.white.opacity(0.42), Color.white.opacity(0.22)], startPoint: .top, endPoint: .bottom)
                        .shadow(.inner(color: Color.white.opacity(0.95), radius: size * 0.005, x: size * 0.005, y: size * 0.006))
                        .shadow(.inner(color: Color.white.opacity(0.5), radius: size * 0.03, x: 0, y: size * 0.012))
                ), lines: nil)
                .shadow(color: Color.black.opacity(0.22), radius: size * 0.04, y: size * 0.012)
                layout(time: nil, lines: AnyShapeStyle(Color.white.opacity(0.94)))
            case .solid:
                let color = settings.color.color
                layout(time: AnyShapeStyle(LinearGradient(colors: [color, color.opacity(0.86)], startPoint: .top, endPoint: .bottom)),
                       lines: AnyShapeStyle(color))
                    .opacity(settings.opacity)
                    .shadow(color: Color.black.opacity(0.22), radius: size * 0.035, y: size * 0.01)
            case .gradient:
                layout(time: AnyShapeStyle(settings.gradient), lines: AnyShapeStyle(settings.gradient))
                    .opacity(settings.opacity)
                    .shadow(color: Color.black.opacity(0.22), radius: size * 0.035, y: size * 0.01)
            case .vibrant:
                layout(time: AnyShapeStyle(vibrant), lines: AnyShapeStyle(vibrant))
                    .opacity(settings.opacity)
                    .blendMode(.plusLighter)
            }
            if settings.texture != .none {
                // The texture lives in the digits only: they cut it out.
                ClockTextureLayer(texture: settings.texture, speed: settings.textureSpeed, animated: !power.reduced)
                    .frame(width: settings.layoutSize.width, height: settings.layoutSize.height)
                    .mask { layout(time: AnyShapeStyle(Color.white), lines: nil) }
                    .opacity(settings.textureStrength * (settings.finish == .glass || settings.texture.isOverlay ? 1 : settings.opacity))
                    .allowsHitTesting(false)
            }
            if settings.depth, let rect, let layer, let subject = layer.subject {
                ScreenAligned(image: subject, screen: layer.frame, rect: rect)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: settings.layoutSize.width, height: settings.layoutSize.height)
    }
}

extension LockClockFace {
    /// A colour from the wallpaper that glows on it: its own hue, light and gently saturated.
    static func vibrant(from average: RGBA?) -> Color {
        guard let average else { return Color.white }
        let color = NSColor(srgbRed: average.r, green: average.g, blue: average.b, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.usingColorSpace(.sRGB)?.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: h, saturation: min(0.55, s * 1.6 + 0.08), brightness: 0.98)
    }

    /// The line below the time.
    @MainActor
    static func info(_ kind: LockClockInfo, now: Date) -> String? {
        switch kind {
        case .none:
            return nil
        case .nowPlaying:
            guard let info = NowPlayingService.shared.info else { return "Not playing" }
            return info.artist.isEmpty ? info.title : "\(info.title) – \(info.artist)"
        case .nextEvent:
            guard let event = CalendarService.shared.next(after: now) else { return "No more events today" }
            return "\(event.title) · \(Fmt.relative(event, now: now))"
        case .battery:
            let battery = BatteryService.shared
            guard battery.hasBattery else { return "Power adapter" }
            return "\(Int((battery.level * 100).rounded())) %" + (battery.isCharging ? " · Charging" : "")
        }
    }
}
