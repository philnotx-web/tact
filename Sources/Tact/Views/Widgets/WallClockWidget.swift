import SwiftUI
import AppKit

// MARK: - Wallpaper clock
//
// The clock of the iPhone lock screen, on the Mac's desktop: tall, thin, narrow
// figures with the date above. In Glass they are cut from Liquid Glass and refract
// the wallpaper; in Solid they are white. With Depth, the subject of the wallpaper
// (found by Vision) stands in front of the figures, like the city in front of the
// time on a lock screen.

struct WallClockMetrics {
    let fontSize: CGFloat
    let date: Bool

    static func fontSize(for size: WidgetSize) -> CGFloat { size == .small ? 150 : 270 }

    var font: NSFont { NSFont.systemFont(ofSize: fontSize, weight: .thin, width: .condensed) }
    var digits: CGSize {
        let size = ("88:88" as NSString).size(withAttributes: [.font: font])
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }
    var dateSize: CGFloat { max(13, (fontSize * 0.085).rounded()) }
    var pad: CGFloat { (fontSize * 0.06).rounded() }
    var size: CGSize {
        CGSize(width: digits.width + pad * 2,
               height: digits.height + (date ? dateSize * 1.25 : 0) + pad * 2)
    }
}

struct WallClockWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @Environment(\.backdropRect) private var rect
    @ObservedObject private var backdrop = DesktopBackdrop.shared

    private var glass: Bool { widget.options.wallGlass ?? true }
    private var depth: Bool { widget.options.clockDepth ?? true }
    private var showsDate: Bool { widget.options.clockDate ?? true }

    var body: some View {
        TimelineView(.everyMinute) { context in
            switch form {
            case .desktop:
                desktop(context.date)
            case .tile(let side):
                Text(time(context.date))
                    .font(.system(size: side * 0.36, weight: .light).width(.condensed))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .padding(side * 0.08)
            case .card:
                VStack(spacing: 2) {
                    Text(dateLine(context.date))
                        .font(.system(size: 13, weight: .semibold))
                    Text(time(context.date))
                        .font(.system(size: 96, weight: .thin).width(.condensed))
                        .monospacedDigit()
                }
                .padding(20)
                .frame(width: Layout.cardWidth)
            }
        }
    }

    private func time(_ date: Date) -> String {
        Fmt.clock(date, seconds: false, h24: widget.options.clock24h)
    }

    private func dateLine(_ date: Date) -> String {
        "\(Fmt.weekday(date)) \(Fmt.longDate(date))"
    }

    /// Date and time, laid out the same for every layer so the layers line up.
    private func face(_ date: Date, _ m: WallClockMetrics, dateOpacity: Double) -> some View {
        VStack(spacing: 0) {
            if m.date {
                Text(dateLine(date))
                    .font(.system(size: m.dateSize, weight: .semibold))
                    .opacity(dateOpacity)
            }
            Text(time(date))
                .font(.system(size: m.fontSize, weight: .thin).width(.condensed))
                .monospacedDigit()
                .kerning(-m.fontSize * 0.01)
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func desktop(_ date: Date) -> some View {
        let m = WallClockMetrics(fontSize: WallClockMetrics.fontSize(for: widget.size), date: showsDate)
        let layer = rect.flatMap { backdrop.layer(for: $0) }
        return ZStack {
            if glass, let rect, let layer {
                // Figures of glass: the wallpaper behind, frosted and magnified, inside the glyphs …
                ScreenAligned(image: layer.frost, screen: layer.frame, rect: rect)
                    .scaleEffect(1.05)
                    .mask { face(date, m, dateOpacity: 0).foregroundStyle(Color.white) }
                // … a veil, and rims of light along the glyph edges.
                face(date, m, dateOpacity: 1)
                    .foregroundStyle(
                        LinearGradient(colors: [Color.white.opacity(0.42), Color.white.opacity(0.22)], startPoint: .top, endPoint: .bottom)
                            .shadow(.inner(color: Color.white.opacity(0.95), radius: m.fontSize * 0.005, x: m.fontSize * 0.005, y: m.fontSize * 0.006))
                            .shadow(.inner(color: Color.white.opacity(0.5), radius: m.fontSize * 0.03, x: 0, y: m.fontSize * 0.012))
                    )
                    .shadow(color: Color.black.opacity(0.22), radius: m.fontSize * 0.04, y: m.fontSize * 0.012)
                // The date stays solid white.
                if m.date {
                    face(date, m, dateOpacity: 1)
                        .foregroundStyle(Color.white.opacity(0.94))
                        .mask(alignment: .top) { Rectangle().frame(height: m.dateSize * 1.3) }
                }
            } else {
                face(date, m, dateOpacity: 1)
                    .foregroundStyle(LinearGradient(colors: [Color.white.opacity(0.98), Color.white.opacity(0.74)],
                                                    startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color.black.opacity(0.25), radius: m.fontSize * 0.04, y: m.fontSize * 0.012)
            }
            // The subject of the wallpaper in front of the time.
            if depth, let rect, let layer, let subject = layer.subject {
                ScreenAligned(image: subject, screen: layer.frame, rect: rect)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: m.size.width, height: m.size.height)
        .task(id: depth) { if depth { DesktopBackdrop.shared.need(.subject) } }
    }
}
