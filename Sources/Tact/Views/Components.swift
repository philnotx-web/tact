import SwiftUI
import AppKit

/// How a widget is drawn.
enum WidgetForm: Equatable {
    /// On the desktop, in its small or medium size.
    case desktop
    /// As a tile on the Dock shelf with the given height.
    case tile(CGFloat)
    /// The expanded panel that opens from a tile or a menu bar item.
    case card
}

// MARK: - Router

/// Draws any widget in any form, with the right style applied.
struct WidgetView: View {
    let widget: WidgetInstance
    let form: WidgetForm
    var styleOverride: ResolvedStyle? = nil

    @EnvironmentObject private var model: TactModel

    var body: some View {
        let style = styleOverride ?? model.style(for: widget)
        switch form {
        case .desktop:
            let size = widget.desktopSize
            if widget.isFreestanding {
                WidgetContent(widget: widget, form: form)
                    .frame(width: size.width, height: size.height)
                    .environment(\.tactStyle, style)
            } else {
                WidgetContent(widget: widget, form: form)
                    .frame(width: size.width, height: size.height)
                    .environment(\.tactStyle, style)
                    .tactSurface(style, radius: style.radius(22), appearance: model.appearance)
            }
        case .tile(let side):
            let width = widget.tileWidth(side)
            WidgetContent(widget: widget, form: form)
                .frame(width: width, height: side)
                .environment(\.tactStyle, style)
                .tileSurface(
                    style,
                    radius: style.radius(side * 0.225),
                    ownMaterial: widget.style.material != nil,
                    appearance: model.appearance
                )
        case .card:
            WidgetContent(widget: widget, form: form)
                .environment(\.tactStyle, style)
        }
    }
}

struct WidgetContent: View {
    let widget: WidgetInstance
    let form: WidgetForm

    var body: some View {
        switch widget.kind {
        case .nowPlaying: NowPlayingWidget(widget: widget, form: form)
        case .clock: ClockWidget(widget: widget, form: form)
        case .nextEvent: EventWidget(widget: widget, form: form)
        case .battery: BatteryWidget(widget: widget, form: form)
        case .focusTimer: FocusTimerWidget(widget: widget, form: form)
        case .note: NoteWidget(widget: widget, form: form)
        case .crypto: CryptoWidget(widget: widget, form: form)
        case .claudeUsage: ClaudeUsageWidget(widget: widget, form: form)
        case .unread: UnreadWidget(widget: widget, form: form)
        case .equalizer: EqualizerWidget(widget: widget, form: form)
        case .weather: WeatherWidget(widget: widget, form: form)
        case .clipboard: ClipboardWidget(widget: widget, form: form)
        case .fileShelf: FileShelfWidget(widget: widget, form: form)
        case .system: SystemWidget(widget: widget, form: form)
        case .volume: VolumeWidget(widget: widget, form: form)
        case .turntable: TurntableWidget(widget: widget, form: form)
        case .bigClock: BigClockWidget(widget: widget, form: form)
        case .habitat: HabitatWidget(widget: widget, form: form)
        case .wallClock: WallClockWidget(widget: widget, form: form)
        case .sculpture: SculptureWidget(widget: widget, form: form)
        case .lyrics: LyricsWidget(widget: widget, form: form)
        }
    }
}

/// Root of a desktop widget panel.
struct DesktopWidgetHost: View {
    let widgetID: UUID
    @EnvironmentObject private var model: TactModel
    /// The panel on screen, followed live (also while it is dragged).
    @State private var panelFrame: NSRect?
    @State private var visible = true

    var body: some View {
        if let widget = model.widget(id: widgetID) {
            WidgetView(widget: widget, form: .desktop)
                .environment(\.backdropRect, panelFrame.map { $0.insetBy(dx: Layout.panelMargin, dy: Layout.panelMargin) })
                .environment(\.surfaceVisible, visible)
                .padding(Layout.panelMargin)
                .background(WindowFrameReader(onChange: { panelFrame = $0 }, onVisible: { visible = $0 }))
        }
    }
}

/// Reports where its window is on screen, now and whenever it moves.
struct WindowFrameReader: NSViewRepresentable {
    let onChange: (NSRect) -> Void
    /// Whether any of the window can be seen (false while other windows cover it).
    var onVisible: ((Bool) -> Void)? = nil

    func makeNSView(context: Context) -> FrameReportingView {
        let view = FrameReportingView()
        view.onChange = onChange
        view.onVisible = onVisible
        return view
    }

    func updateNSView(_ view: FrameReportingView, context: Context) {
        view.onChange = onChange
        view.onVisible = onVisible
    }
}

/// Once a second, on the second: everything that shows time moves at the same moment, so
/// all of it is worked out and drawn in one go instead of each view waking the Mac by itself.
struct EverySecond: TimelineSchedule {
    var paused = false

    func entries(from start: Date, mode: Mode) -> AnyIterator<Date> {
        var next: Date? = start
        return AnyIterator {
            guard let now = next else { return nil }
            next = paused ? nil : Date(timeIntervalSinceReferenceDate: now.timeIntervalSinceReferenceDate.rounded(.down) + 1)
            return now
        }
    }
}

private struct SurfaceVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// False while the widget's window is covered completely: animations can rest.
    var surfaceVisible: Bool {
        get { self[SurfaceVisibleKey.self] }
        set { self[SurfaceVisibleKey.self] = newValue }
    }
}

final class FrameReportingView: NSView {
    var onChange: ((NSRect) -> Void)?
    var onVisible: ((Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var lastVisible: Bool?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        guard let window else { return }
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeOcclusionStateNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.report() }
            })
        }
        DispatchQueue.main.async { [weak self] in self?.report() }
    }

    private func report() {
        guard let window else { return }
        onChange?(window.frame)
        let visible = window.occlusionState.contains(.visible)
        if visible != lastVisible {
            lastVisible = visible
            onVisible?(visible)
        }
    }

    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
}

/// Root of the floating card that opens from a shelf tile or a menu bar item.
struct CardContent: View {
    let widgetID: UUID
    @EnvironmentObject private var model: TactModel

    var body: some View {
        if let widget = model.widget(id: widgetID) {
            let style = model.style(for: widget)
            WidgetView(widget: widget, form: .card)
                .frame(width: Layout.cardWidth)
                .tactSurface(style, radius: style.radius(22), appearance: model.appearance)
                .padding(Layout.cardMargin)
        }
    }
}

// MARK: - Dock shelf

struct ShelfView: View {
    enum Mode { case live, preview }

    let mode: Mode
    var onTap: (WidgetInstance) -> Void = { _ in }

    @EnvironmentObject private var model: TactModel

    var body: some View {
        let (widgets, metrics) = model.shelfLayout()
        let style = model.style(for: .dock)
        HStack(alignment: .bottom, spacing: metrics.spacing) {
            ForEach(widgets) { widget in
                ShelfTile(
                    widget: widget,
                    side: metrics.side,
                    magnify: model.config.dock.magnify,
                    selected: mode == .preview && model.selectedWidgetID == widget.id
                ) {
                    onTap(widget)
                }
            }
        }
        .padding(metrics.padding)
        .frame(width: metrics.contentSize.width, height: metrics.contentSize.height)
        .tactSurface(style, radius: style.radius(metrics.side * 0.34 + metrics.padding * 0.5), appearance: model.appearance)
        .padding(.horizontal, metrics.margin)
        .padding(.bottom, metrics.margin)
        .padding(.top, metrics.margin + metrics.headroom)
    }
}

struct ShelfTile: View {
    let widget: WidgetInstance
    let side: CGFloat
    let magnify: Bool
    let selected: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        WidgetView(widget: widget, form: .tile(side))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2.5)
                        .padding(-4)
                }
            }
            .scaleEffect(hovering && magnify ? 1.08 : 1, anchor: .bottom)
            .animation(.spring(response: 0.28, dampingFraction: 0.68), value: hovering)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture(perform: action)
            .help(widget.kind.title)
    }
}

// MARK: - Building blocks

/// A cover on its way in: soft, a touch large and see-through, then settled.
private struct CoverFade: ViewModifier {
    let amount: Double

    func body(content: Content) -> some View {
        content
            .blur(radius: 10 * amount)
            .scaleEffect(1 + 0.06 * amount)
            .opacity(1 - amount)
    }
}

struct ArtworkView: View {
    let image: NSImage?
    var cornerRadius: CGFloat
    var symbol: String = "music.note"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(LinearGradient(
                colors: [Color(white: 0.62), Color(white: 0.40)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
            .overlay {
                // A new song's cover fades in over the old one, sharpening as it comes.
                ZStack {
                    if let image {
                        Image(nsImage: image)
                            .fillsFrame()
                            .id(ObjectIdentifier(image))
                            .transition(.asymmetric(
                                insertion: .modifier(active: CoverFade(amount: 1), identity: CoverFade(amount: 0)),
                                removal: .opacity
                            ))
                    } else {
                        GeometryReader { geo in
                            Image(systemName: symbol)
                                .font(.system(size: min(geo.size.width, geo.size.height) * 0.36, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.9))
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                        .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.5), value: image.map(ObjectIdentifier.init))
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            }
    }
}

struct ControlButton: View {
    let symbol: String
    let size: CGFloat
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size * 1.9, height: size * 1.9)
                .background {
                    Circle().fill(Color.primary.opacity(hovering ? 0.12 : 0))
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct PlaybackControls: View {
    var size: CGFloat = 14
    var spacing: CGFloat = 10
    var showsSkip = true

    @EnvironmentObject private var player: NowPlayingService

    var body: some View {
        HStack(spacing: spacing) {
            if showsSkip {
                ControlButton(symbol: "backward.fill", size: size) { player.previous() }
            }
            ControlButton(symbol: player.info?.isPlaying == true ? "pause.fill" : "play.fill", size: size * 1.25) {
                player.togglePlayPause()
            }
            if showsSkip {
                ControlButton(symbol: "forward.fill", size: size) { player.next() }
            }
        }
    }
}

struct ProgressBarView: View {
    let progress: Double
    var height: CGFloat = 4
    var tint: Color = .primary
    @Environment(\.tactStyle) private var style

    var body: some View {
        GeometryReader { geo in
            let clamped = CGFloat(min(max(progress, 0), 1))
            let k = style.relief
            if k > 0 {
                // A tube lying in a groove.
                ZStack(alignment: .leading) {
                    Capsule().fill(tint.opacity(0.14).shadow(.inner(color: .black.opacity(0.35 * k), radius: height * 0.25, y: height * 0.18)))
                    Capsule()
                        .fill(tint
                            .shadow(.inner(color: .white.opacity(0.55 * k), radius: height * 0.18, y: height * 0.20))
                            .shadow(.inner(color: .black.opacity(0.30 * k), radius: height * 0.22, y: -height * 0.18)))
                        .frame(width: max(height, geo.size.width * clamped))
                }
            } else {
                ZStack(alignment: .leading) {
                    Capsule().fill(tint.opacity(0.18))
                    Capsule()
                        .fill(tint.opacity(0.85))
                        .frame(width: max(height, geo.size.width * clamped))
                }
            }
        }
        .frame(height: height)
    }
}

struct RingView: View {
    let progress: Double
    var lineWidth: CGFloat = 5
    var tint: Color = .accentColor

    @Environment(\.tactStyle) private var style

    var body: some View {
        let outline = ProgressOutline(kind: style.ringShape)
        let k = style.relief
        ZStack {
            if k > 0 {
                outline.stroke(Color.primary.opacity(0.10).shadow(.inner(color: .black.opacity(0.40 * k), radius: lineWidth * 0.2, y: lineWidth * 0.14)),
                               style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
            } else {
                outline.stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
            }
            outline
                .trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                .stroke(k > 0
                        ? AnyShapeStyle(tint
                            .shadow(.inner(color: .white.opacity(0.55 * k), radius: lineWidth * 0.16, x: -lineWidth * 0.06, y: lineWidth * 0.16))
                            .shadow(.inner(color: .black.opacity(0.32 * k), radius: lineWidth * 0.2, x: lineWidth * 0.05, y: -lineWidth * 0.15)))
                        : AnyShapeStyle(tint), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .padding(lineWidth / 2)
    }
}

/// A closed outline that starts at the top and runs clockwise, so a trimmed
/// copy fills like a clock: a circle, a hexagon or a square.
struct ProgressOutline: Shape {
    var kind: RingShape

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        switch kind {
        case .circle:
            path.addArc(center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(270), clockwise: false)
        case .hexagon:
            let points = (0..<6).map { i -> CGPoint in
                let angle = (-90 + Double(i) * 60) * .pi / 180
                return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            }
            path.move(to: points[0])
            points.dropFirst().forEach { path.addLine(to: $0) }
            path.closeSubpath()
        case .square:
            let side = radius * 1.8
            let box = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
            path.move(to: CGPoint(x: box.midX, y: box.minY))
            path.addLine(to: CGPoint(x: box.maxX, y: box.minY))
            path.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
            path.addLine(to: CGPoint(x: box.minX, y: box.maxY))
            path.addLine(to: CGPoint(x: box.minX, y: box.minY))
            path.closeSubpath()
        }
        return path
    }
}

/// Small caption with an SF Symbol, used at the top of widgets.
struct WidgetCaption: View {
    let symbol: String
    let text: String
    @Environment(\.tactStyle) private var style

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(style.titleFont(11))
                .lineLimit(1)
        }
        .foregroundStyle(.secondary)
    }
}

// MARK: - Filling pictures

extension Image {
    /// Fills its frame, as decoration. The part that sticks out of the frame is hidden by
    /// `clipped()` or `clipShape()`, yet it would still take the clicks meant for whatever
    /// lies there: a square wallpaper once covered the switch above the clock's preview.
    func fillsFrame() -> some View {
        resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fill)
            .allowsHitTesting(false)
    }
}

// MARK: - Real Dock icon

/// The cover art drawn into Tact's own Dock icon while something plays.
struct DockTileArtwork: View {
    let artwork: NSImage
    let progress: Double
    let isPlaying: Bool

    var body: some View {
        ZStack {
            Image(nsImage: artwork)
                .fillsFrame()
                .frame(width: 104, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 23, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                }
            VStack {
                Spacer()
                ProgressBarView(progress: progress, height: 5, tint: .white)
                    .frame(width: 72)
                    .shadow(color: Color.black.opacity(0.45), radius: 2)
                    .padding(.bottom, 20)
            }
            if !isPlaying {
                Image(systemName: "pause.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.5), radius: 4)
            }
        }
        .frame(width: 128, height: 128)
        .shadow(color: Color.black.opacity(0.28), radius: 3, x: 0, y: 2)
    }
}
