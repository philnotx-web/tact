import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Layout

/// One item of the Tact Dock.
enum BarEntry: Identifiable, Equatable {
    case app(DockApp)
    case spacer(Int)
    case separator(Int)
    case widget(WidgetInstance)
    case stack
    case trash

    var id: String {
        switch self {
        case .app(let app): return "app:" + app.id
        case .spacer(let n): return "spacer:\(n)"
        case .separator(let n): return "separator:\(n)"
        case .widget(let widget): return "widget:" + widget.id.uuidString
        case .stack: return "stack"
        case .trash: return "trash"
        }
    }

    func width(icon: CGFloat) -> CGFloat {
        switch self {
        case .app, .trash, .stack: return icon
        case .spacer: return (icon / 2).rounded()
        case .separator: return 1
        case .widget(let widget): return widget.size == .medium ? ShelfMetrics.wideWidth(icon) : icon
        }
    }
}

/// Geometry of the Tact Dock, shared by the view and its panel so both agree.
/// The panel ends at the bottom edge of the screen, so the pointer reaches the bar
/// there: every item reaches down to the edge and has no gaps to its neighbours.
struct BarMetrics: Equatable {
    var icon: CGFloat
    var padding: CGFloat
    var spacing: CGFloat
    var margin: CGFloat
    var headroom: CGFloat
    /// Space between the glass and the bottom edge of the screen.
    var gap: CGFloat
    var widths: [CGFloat]

    init(icon: CGFloat, entries: [BarEntry], magnify: Bool, gap: CGFloat) {
        self.icon = icon
        padding = max(5, (icon * 0.16).rounded())
        spacing = max(3, (icon * 0.1).rounded())
        margin = Layout.panelMargin
        self.gap = gap
        // Room above the bar for magnified icons and the name label.
        headroom = (magnify ? (icon * BarMetrics.magnification - icon).rounded() : 0) + 34
        widths = entries.map { $0.width(icon: icon) }
    }

    static let magnification: CGFloat = 1.28

    var glassHeight: CGFloat { icon + padding * 2 }

    /// The glass.
    var contentSize: CGSize {
        let gaps = spacing * CGFloat(max(widths.count - 1, 0))
        return CGSize(width: padding * 2 + widths.reduce(0, +) + gaps, height: glassHeight)
    }

    var panelSize: CGSize {
        CGSize(width: contentSize.width + margin * 2, height: glassHeight + gap + margin + headroom)
    }

    /// Left edge of entry `index`, measured from the left edge of the bar body.
    func offset(_ index: Int) -> CGFloat {
        padding + widths.prefix(index).reduce(0, +) + spacing * CGFloat(index)
    }

    /// The part around an item that still belongs to it: half the gap to each
    /// neighbour, the padding above and everything down to the screen edge.
    var slot: EdgeInsets {
        EdgeInsets(top: padding, leading: spacing / 2, bottom: padding + gap, trailing: spacing / 2)
    }
}

/// Whether the live bar is showing, and whether the change should animate.
@MainActor
final class BarVisibility: ObservableObject {
    /// For previews, which never hide.
    static let alwaysShown = BarVisibility()

    @Published private(set) var shown = true
    /// Whether the pointer is over the bar itself (glass and the strip below it).
    @Published private(set) var pointerInside = false
    /// While a widget is dragged, the panel keeps the pointer even above the bar.
    private(set) var dragging = false
    private(set) var animated = true

    func setDragging(_ value: Bool) { dragging = value }

    func setPointerInside(_ value: Bool) {
        if value != pointerInside { pointerInside = value }
    }

    /// The live bar's item under the pointer, worked out from the real pointer
    /// position. (SwiftUI's own hover tracking gets a stale position after a menu
    /// closes and briefly lit up an icon further left.)
    @Published private(set) var hoveredID: String?

    func setHovered(_ id: String?) {
        if id != hoveredID { hoveredID = id }
    }

    func set(_ value: Bool, animated: Bool) {
        guard value != shown else { return }
        self.animated = animated
        shown = value
    }
}

/// The appear and disappear animations.
struct BarAppear: ViewModifier {
    let shown: Bool
    let style: BarAnimation
    let travel: CGFloat

    func body(content: Content) -> some View {
        switch style {
        case .slide, .bounce:
            content.offset(y: shown ? 0 : travel).opacity(shown ? 1 : 0)
        case .pop:
            content.scaleEffect(shown ? 1 : 0.35, anchor: .bottom).opacity(shown ? 1 : 0)
        case .float:
            content
                .blur(radius: shown ? 0 : 18)
                .scaleEffect(shown ? 1 : 1.12, anchor: .bottom)
                .offset(y: shown ? 0 : -26)
                .opacity(shown ? 1 : 0)
        case .fade, .instant:
            content.opacity(shown ? 1 : 0)
        }
    }

    static func animation(_ style: BarAnimation, showing: Bool) -> Animation? {
        switch style {
        case .slide: return showing ? .spring(response: 0.34, dampingFraction: 0.88) : .easeIn(duration: 0.2)
        case .bounce: return showing ? .spring(response: 0.5, dampingFraction: 0.52) : .easeIn(duration: 0.2)
        case .pop: return showing ? .spring(response: 0.32, dampingFraction: 0.6) : .easeIn(duration: 0.16)
        case .float: return showing ? .easeOut(duration: 0.42) : .easeIn(duration: 0.24)
        case .fade: return .easeInOut(duration: 0.22)
        case .instant: return nil
        }
    }
}

@MainActor
enum BarLayout {
    static let minIcon: CGFloat = 28

    /// The widest the live bar may be on its screen.
    static var liveFitWidth: CGFloat? {
        BarScreen.current.map { $0.frame.width - 16 }
    }

    static func entries(model: TactModel, apps: DockAppsService) -> [BarEntry] {
        let slots: [BarEntry] = apps.slots.map { slot in
            switch slot {
            case .app(let app): return .app(app)
            case .spacer(let n): return .spacer(n)
            }
        }
        // Widgets can sit right after an app or gap; the rest follow the apps.
        let widgets = model.widgets(on: .dock)
        let slotIDs = Set(slots.map(\.id))
        let grouped = widgets.filter { widget in widget.dockAnchor.map { !slotIDs.contains($0) } ?? true }
        var entries: [BarEntry] = []
        for slot in slots {
            entries.append(slot)
            entries += widgets.filter { $0.dockAnchor == slot.id }.map { .widget($0) }
        }
        if !grouped.isEmpty {
            entries.append(.separator(1))
            entries += grouped.map { .widget($0) }
        }
        // Downloads sits after the item it was moved behind, otherwise at the end.
        let dock = model.config.dock
        var stackPlaced = false
        if dock.barShowsDownloads, let anchor = dock.barStackAnchor,
           let index = entries.firstIndex(where: { $0.id == anchor }) {
            entries.insert(.stack, at: index + 1)
            stackPlaced = true
        }
        let stackAtEnd = dock.barShowsDownloads && !stackPlaced
        if stackAtEnd || dock.barShowsTrash {
            entries.append(.separator(2))
        }
        if stackAtEnd { entries.append(.stack) }
        if dock.barShowsTrash { entries.append(.trash) }
        return entries
    }

    /// The bar's items and geometry. In the live bar the icons shrink, like the
    /// system Dock's, until the bar fits the screen width.
    static func make(model: TactModel, apps: DockAppsService, fitting width: CGFloat?, icon: CGFloat? = nil) -> (entries: [BarEntry], metrics: BarMetrics) {
        let entries = entries(model: model, apps: apps)
        let magnify = model.config.dock.magnify
        var size = (icon ?? CGFloat(model.config.dock.barIconSize)).rounded()
        let gap = CGFloat(model.config.dock.barBottomGap)
        var metrics = BarMetrics(icon: size, entries: entries, magnify: magnify, gap: gap)
        if let width {
            while metrics.contentSize.width > width, size > minIcon {
                size -= 1
                metrics = BarMetrics(icon: size, entries: entries, magnify: magnify, gap: gap)
            }
        }
        return (entries, metrics)
    }
}

/// Reports the frame of each bar item so the name label can sit above it.
private struct BarItemFrameKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

// MARK: - The bar

/// Tact's own Dock: apps, widgets and the Trash on one sheet of glass.
struct DockBarView: View {
    enum Mode { case live, preview }

    let mode: Mode
    /// Fixed icon size for the editor preview.
    var previewIcon: CGFloat = 40
    /// How much the editor preview is scaled down, so drags follow the pointer.
    var previewScale: CGFloat = 1
    /// Only the live bar hides. Observed, so showing and hiding redraws the bar
    /// even when nothing else changed.
    @ObservedObject var visibility: BarVisibility = .alwaysShown
    var onWidgetTap: (WidgetInstance) -> Void = { _ in }
    var onStackTap: () -> Void = {}

    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var apps: DockAppsService
    @State private var hoveredID: String?
    /// The widget being dragged, how far, and where it sat when the drag began.
    /// The dragged item is drawn at that spot plus the pointer's way, whatever
    /// place in the order it has reached by now.
    @State private var dragID: UUID?
    @State private var dragTranslation: CGFloat = 0
    @State private var dragStartX: CGFloat = 0
    /// The app icon being dragged.
    @State private var appDragID: String?
    /// How far the dragged app is lifted above the bar (negative: up), and whether
    /// letting go now takes it out of the Dock.
    @State private var appDragLift: CGFloat = 0
    @State private var appRemoving = false
    /// Whether the Downloads stack is being dragged.
    @State private var stackDragging = false

    var body: some View {
        let fitWidth = mode == .live ? BarLayout.liveFitWidth : nil
        let layout = BarLayout.make(
            model: model,
            apps: apps,
            fitting: fitWidth,
            icon: mode == .preview ? previewIcon : nil
        )
        let metrics = layout.metrics
        let style = model.style(for: .dock)
        let shown = visibility.shown
        let animation = model.config.dock.barAnimation
        let positions = Dictionary(
            layout.entries.indices.map { (layout.entries[$0].id, metrics.offset($0)) },
            uniquingKeysWith: { first, _ in first }
        )
        HStack(alignment: .top, spacing: 0) {
            ForEach(layout.entries) { entry in
                let x = positions[entry.id] ?? 0
                item(entry, metrics: metrics, x: x)
                    // While dragging, a new order moves the layout at once (no animation
                    // to fight the pointer). The neighbours glide over from where they
                    // were; the dragged item is drawn right under the pointer.
                    .animation(glide(for: entry)) { $0.modifier(GlideEffect(x: x, target: x)) }
                    .zIndex(isDragged(entry) ? 1 : 0)
                    .anchorPreference(key: BarItemFrameKey.self, value: .bounds) { [entry.id: $0] }
                    .transition(transition(for: entry))
            }
        }
        // The Dock's look reaches its icons, and text stays readable on light themes.
        .environment(\.tactStyle, style)
        .modifier(OptionalColorScheme(scheme: style.preferredScheme(appearance: model.appearance)))
        .padding(.horizontal, metrics.padding - metrics.spacing / 2)
        .frame(width: metrics.contentSize.width, height: metrics.glassHeight + metrics.gap, alignment: .top)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                // Nearly invisible, so the strip below the glass still takes the pointer.
                Color.black.opacity(0.012)
                // Floating items bring their own backdrop; there is no sheet.
                switch style.itemLayout {
                case .floating:
                    EmptyView()
                case .shelf:
                    // The icons stand on a glass shelf across their lower part.
                    ShelfBackdrop(style: style, height: metrics.padding + metrics.icon * 0.42, appearance: model.appearance)
                        .frame(height: metrics.glassHeight, alignment: .bottom)
                case .stage:
                    StageBackdrop(style: style, radius: style.radius(metrics.icon * 0.32 + metrics.padding * 0.6), appearance: model.appearance)
                        .frame(height: metrics.glassHeight)
                default:
                    Color.clear
                        .tactSurface(style, radius: style.radius(metrics.icon * 0.32 + metrics.padding * 0.6), appearance: model.appearance)
                        .frame(height: metrics.glassHeight)
                }
            }
        }
        .overlayPreferenceValue(BarItemFrameKey.self) { frames in
            GeometryReader { geo in
                if let id = activeHover, let anchor = frames[id], let title = title(for: id, in: layout.entries) {
                    let rect = geo[anchor]
                    let lift = model.config.dock.magnify && !id.hasPrefix("widget:")
                        ? metrics.icon * (BarMetrics.magnification - 1)
                        : 0
                    BarLabel(text: title)
                        .fixedSize()
                        .position(x: rect.midX, y: rect.minY - lift - 14)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeOut(duration: 0.12), value: activeHover)
        .modifier(BarAppear(shown: shown, style: animation, travel: metrics.glassHeight + metrics.gap + 12))
        .animation(visibility.animated ? BarAppear.animation(animation, showing: shown) : nil, value: shown)
        .padding(.horizontal, metrics.margin)
        .padding(.top, metrics.margin + metrics.headroom)
        .onChange(of: shown) { _, value in
            if !value { hoveredID = nil }
        }
        .onChange(of: visibility.pointerInside) { _, inside in
            // The panel stops taking the pointer outside the bar, so no exit event arrives.
            if !inside { hoveredID = nil }
        }
    }

    private func isDragged(_ entry: BarEntry) -> Bool {
        switch entry {
        case .app(let app): return appDragID == app.id
        case .widget(let widget): return dragID == widget.id
        case .stack: return stackDragging
        default: return false
        }
    }

    private var isDragging: Bool { appDragID != nil || dragID != nil || stackDragging }

    /// Neighbours glide while something is dragged. Otherwise the layout's own
    /// animation (opening, quitting) moves the items, and gliding stays off.
    private func glide(for entry: BarEntry) -> Animation? {
        isDragging && !isDragged(entry) ? .spring(response: 0.28, dampingFraction: 0.82) : nil
    }

    /// Where the dragged item is drawn, relative to its place in the layout:
    /// its spot when the drag began plus the pointer's way.
    private func dragOffset(at x: CGFloat) -> CGFloat {
        dragStartX + dragTranslation - x
    }

    /// The layout as it stands right now, for the drag handlers.
    private func currentLayout() -> (entries: [BarEntry], metrics: BarMetrics) {
        BarLayout.make(
            model: model,
            apps: apps,
            fitting: mode == .live ? BarLayout.liveFitWidth : nil,
            icon: mode == .preview ? previewIcon : nil
        )
    }

    /// Apps leave the way the Quit setting says; everything comes in with a pop.
    private func transition(for entry: BarEntry) -> AnyTransition {
        let pop = AnyTransition.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity)
        guard case .app = entry else { return pop }
        return .asymmetric(insertion: pop, removal: model.config.dock.quitAnimation.removal)
    }

    @ViewBuilder
    private func item(_ entry: BarEntry, metrics: BarMetrics, x: CGFloat) -> some View {
        switch entry {
        case .app(let app):
            BarAppIcon(
                app: app,
                size: metrics.icon,
                slot: metrics.slot,
                dotOffset: metrics.padding * 0.58,
                magnify: model.config.dock.magnify,
                interactive: mode == .live,
                dragOffset: appDragID == app.id ? dragOffset(at: x) : 0,
                lift: appDragID == app.id ? appDragLift : 0,
                removing: appDragID == app.id && appRemoving,
                hovered: hoverBinding(entry.id),
                onDrag: { translation in
                    appDragChanged(app, CGSize(width: translation.width / previewScale, height: translation.height / previewScale))
                },
                onDragEnd: { appDragEnded(app) }
            )
        case .spacer:
            Color.clear
                .frame(width: entry.width(icon: metrics.icon), height: metrics.icon)
                .padding(metrics.slot)
        case .separator:
            Rectangle()
                .fill(Color.primary.opacity([.floating, .shelf].contains(model.style(for: .dock).itemLayout) ? 0 : 0.22))
                .frame(width: 1, height: metrics.icon * 0.62)
                .frame(height: metrics.icon)
                .padding(metrics.slot)
        case .widget(let widget):
            BarWidgetTile(
                widget: widget,
                side: metrics.icon,
                width: entry.width(icon: metrics.icon),
                slot: metrics.slot,
                magnify: model.config.dock.magnify,
                selected: mode == .preview && model.selectedWidgetID == widget.id,
                // On the real Dock a widget is used, not moved: dragging belongs to
                // its own controls (the volume slider). It is arranged in Tact.
                live: mode == .live,
                dragOffset: dragID == widget.id ? dragOffset(at: x) : 0,
                hovered: hoverBinding(entry.id),
                action: {
                    if mode == .live { onWidgetTap(widget) } else { model.select(widget.id) }
                },
                onDrag: { translation in dragChanged(widget, translation / previewScale) },
                onDragEnd: { dragEnded() }
            )
        case .stack:
            BarStackIcon(
                size: metrics.icon,
                slot: metrics.slot,
                magnify: model.config.dock.magnify,
                interactive: mode == .live,
                dragOffset: stackDragging ? dragOffset(at: x) : 0,
                hovered: hoverBinding(entry.id),
                action: onStackTap,
                onDrag: { translation in stackDragChanged(translation / previewScale) },
                onDragEnd: { stackDragEnded() }
            )
        case .trash:
            BarTrashIcon(
                size: metrics.icon,
                slot: metrics.slot,
                magnify: model.config.dock.magnify,
                interactive: mode == .live,
                hovered: hoverBinding(entry.id)
            )
        }
    }

    // MARK: Reordering

    /// Notes where the item sits as its drag begins; it is drawn from there.
    private func beginDrag(_ id: String) -> CGFloat {
        let (entries, metrics) = currentLayout()
        let x = entries.firstIndex { $0.id == id }.map { metrics.offset($0) } ?? 0
        dragStartX = x
        visibility.setDragging(true)
        hoveredID = nil
        return x
    }

    /// Takes steps through the order while the item is more than half past a
    /// neighbour: several at once after a quick flick. Each step changes the
    /// layout without animation; `step` says whether it could go that way.
    private func follow(_ id: String, to target: CGFloat, step: (_ forward: Bool, _ entries: [BarEntry], _ index: Int, _ width: (BarEntry) -> CGFloat) -> Bool) {
        for _ in 0..<12 {
            let (entries, metrics) = currentLayout()
            guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
            let x = metrics.offset(index)
            let offset = target - x
            func width(_ entry: BarEntry) -> CGFloat { entry.width(icon: metrics.icon) + metrics.spacing }
            let moved: Bool
            if offset > 0, index + 1 < entries.count, offset > width(entries[index + 1]) / 2 {
                moved = step(true, entries, index, width)
            } else if offset < 0, index > 0, -offset > width(entries[index - 1]) / 2 {
                moved = step(false, entries, index, width)
            } else {
                return
            }
            // Stop where a step changed nothing.
            let after = currentLayout()
            guard moved, let newIndex = after.entries.firstIndex(where: { $0.id == id }),
                  after.metrics.offset(newIndex) != x else { return }
            Haptics.play(model.config.general.hapticSnap)
        }
    }

    /// Follows the pointer; once the tile is past half of its neighbour, they swap.
    private func dragChanged(_ widget: WidgetInstance, _ translation: CGFloat) {
        let id = "widget:" + widget.id.uuidString
        let start: CGFloat
        if dragID != widget.id {
            dragID = widget.id
            start = beginDrag(id)
        } else {
            start = dragStartX
        }
        dragTranslation = translation
        follow(id, to: start + translation) { forward, entries, index, _ in
            moveWidget(widget.id, entries: entries, from: index, forward: forward)
        }
    }

    /// Moves a dragged widget one item over: past another widget, in between
    /// apps, or back to the widgets after the apps. False where it can't go.
    private func moveWidget(_ id: UUID, entries: [BarEntry], from index: Int, forward: Bool) -> Bool {
        let neighbour = entries[forward ? index + 1 : index - 1]
        /// The last item before `position` a widget can sit after (an app or a gap).
        func anchor(before position: Int) -> String? {
            entries[..<position].last { entry in
                if case .app = entry { return true }
                if case .spacer = entry { return true }
                return false
            }?.id
        }
        let hasGroup = entries.contains { if case .separator(1) = $0 { return true }; return false }
        // Downloads stays where it is when the widget it sits behind moves away.
        let ownID = "widget:" + id.uuidString
        if model.config.dock.barStackAnchor == ownID, neighbour != .stack {
            model.config.dock.barStackAnchor = index > 0 ? entries[index - 1].id : nil
        }
        let move: () -> Void
        switch neighbour {
        case .stack:
            // Downloads steps aside: in front of the widget, or behind it.
            if forward {
                move = { model.config.dock.barStackAnchor = index > 0 ? entries[index - 1].id : nil }
            } else {
                move = { model.config.dock.barStackAnchor = ownID }
            }
        case .widget(let other):
            move = { model.placeDockWidget(id, besides: other.id, before: !forward) }
        case .app, .spacer:
            if forward {
                move = { model.placeDockWidget(id, after: neighbour.id, first: true) }
            } else {
                // Finder stays first: nothing can go in front of it.
                guard let target = anchor(before: index - 1) else { return false }
                move = { model.placeDockWidget(id, after: target, first: false) }
            }
        case .separator(1):
            if forward {
                move = { model.placeDockWidget(id, after: nil, first: true) }
            } else {
                guard let target = anchor(before: index - 1) else { return false }
                move = { model.placeDockWidget(id, after: target, first: false) }
            }
        case .separator, .trash:
            // Past the last app: back to the widgets after the apps.
            guard forward, !hasGroup else { return false }
            move = { model.placeDockWidget(id, after: nil, first: true) }
        }
        // No animation: the neighbours glide on their own (see `glide(for:)`).
        move()
        return true
    }

    /// Pinned apps (and gaps) after Finder, in Dock order: the ones you can reorder.
    private var reorderableSlots: [DockSlot] {
        apps.slots.dropFirst().filter { slot in
            if case .app(let app) = slot { return app.isPinned }
            return true
        }
    }

    private func appDragChanged(_ app: DockApp, _ drag: CGSize) {
        guard app.isPinned, app.bundleID != "com.apple.finder" else { return }
        let translation = drag.width
        // Pulled up out of the bar, like in the macOS Dock: the icon follows, and
        // past about an icon's height it is taken out when let go.
        let icon = currentLayout().1.icon
        let up = max(0, -drag.height)
        appDragLift = -min(up, icon * 1.25)
        let removing = up > icon * 0.9
        if removing != appRemoving {
            withAnimation(.easeOut(duration: 0.15)) { appRemoving = removing }
            Haptics.play(model.config.general.hapticSnap)
        }
        let id = BarEntry.app(app).id
        let start: CGFloat
        if appDragID != app.id {
            appDragID = app.id
            start = beginDrag(id)
        } else {
            start = dragStartX
        }
        dragTranslation = translation
        // Out of the bar, the others keep their places.
        if removing { return }
        // Widgets sitting after an app move with it.
        let docked = model.widgets(on: .dock)
        for _ in 0..<12 {
            let (entries, metrics) = currentLayout()
            let slots = reorderableSlots
            guard let index = slots.firstIndex(where: { if case .app(let a) = $0 { return a.id == app.id }; return false }),
                  let entryIndex = entries.firstIndex(where: { $0.id == id }) else { return }
            func width(_ slot: DockSlot) -> CGFloat {
                let entry: BarEntry
                switch slot {
                case .app(let a): entry = .app(a)
                case .spacer(let n): entry = .spacer(n)
                }
                let riders = docked.filter { $0.dockAnchor == entry.id }
                var width = riders.reduce(entry.width(icon: metrics.icon) + metrics.spacing) {
                    $0 + BarEntry.widget($1).width(icon: metrics.icon) + metrics.spacing
                }
                // Downloads, sitting behind this app or one of its widgets, moves along.
                let riderIDs = Set([entry.id] + riders.map { "widget:" + $0.id.uuidString })
                if model.config.dock.barShowsDownloads, let anchor = model.config.dock.barStackAnchor, riderIDs.contains(anchor) {
                    width += metrics.icon + metrics.spacing
                }
                return width
            }
            let offset = start + translation - metrics.offset(entryIndex)
            let before = apps.slots
            // The new order is saved when the icon is let go; no animation, the
            // neighbours glide on their own.
            if offset > 0, index + 1 < slots.count, offset > width(slots[index + 1]) / 2 {
                apps.movePinned(app, by: 1, saving: false)
            } else if offset < 0, index > 0, -offset > width(slots[index - 1]) / 2 {
                apps.movePinned(app, by: -1, saving: false)
            } else {
                return
            }
            guard apps.slots != before else { return }
            Haptics.play(model.config.general.hapticSnap)
        }
    }

    /// Downloads moves one item at a time: in between apps, among the widgets,
    /// or back to the end before the Trash.
    private func stackDragChanged(_ translation: CGFloat) {
        let start: CGFloat
        if !stackDragging {
            stackDragging = true
            start = beginDrag(BarEntry.stack.id)
        } else {
            start = dragStartX
        }
        dragTranslation = translation
        follow(BarEntry.stack.id, to: start + translation) { forward, entries, index, _ in
            if forward {
                switch entries[index + 1] {
                case .app, .spacer, .widget, .separator(1):
                    model.config.dock.barStackAnchor = entries[index + 1].id
                case .separator:
                    model.config.dock.barStackAnchor = nil
                case .stack, .trash:
                    return false
                }
            } else {
                // Finder stays first: index 0 is never passed.
                guard index > 1 else { return false }
                model.config.dock.barStackAnchor = entries[index - 2].id
            }
            return true
        }
    }

    /// The item settles into its place from wherever the pointer left it.
    private func endDrag(_ clear: () -> Void) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            clear()
            dragTranslation = 0
        }
        visibility.setDragging(false)
    }

    private func stackDragEnded() {
        endDrag { stackDragging = false }
    }

    private func appDragEnded(_ app: DockApp) {
        let remove = appRemoving
        apps.commitPinnedOrder()
        if remove {
            // Gone in a puff, the way the macOS Dock lets an app go.
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                apps.unpin(app)
                appDragID = nil
                appRemoving = false
                appDragLift = 0
                dragTranslation = 0
            }
            visibility.setDragging(false)
            return
        }
        endDrag {
            appDragID = nil
            appRemoving = false
            appDragLift = 0
        }
    }

    private func dragEnded() {
        endDrag { dragID = nil }
    }

    /// The live bar follows the Dock controller, which knows the real pointer
    /// position; the preview in the Tact window uses SwiftUI's hover.
    private var activeHover: String? {
        mode == .live ? visibility.hoveredID : hoveredID
    }

    private func hoverBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { activeHover == id },
            set: { value in
                guard mode == .preview else { return }
                if value { hoveredID = id } else if hoveredID == id { hoveredID = nil }
            }
        )
    }

    private func title(for id: String, in entries: [BarEntry]) -> String? {
        guard let entry = entries.first(where: { $0.id == id }) else { return nil }
        switch entry {
        case .app(let app): return app.name
        case .widget(let widget): return widget.kind.title
        case .trash: return "Trash"
        case .stack: return "Downloads"
        case .spacer, .separator: return nil
        }
    }
}

extension QuitAnimation {
    /// Timing of the icon leaving; the Dock closes up in the same motion.
    var animation: Animation? {
        switch self {
        case .dissolve: return .easeOut(duration: 0.55)
        case .fade: return .easeInOut(duration: 0.8)
        case .sink: return .spring(response: 0.5, dampingFraction: 0.86)
        case .shrink: return .spring(response: 0.38, dampingFraction: 0.9)
        case .instant: return nil
        }
    }

    var removal: AnyTransition {
        switch self {
        case .dissolve:
            return .modifier(active: DissolveEffect(amount: 1), identity: DissolveEffect(amount: 0))
        case .fade:
            return .opacity
        case .sink:
            return .offset(y: 140).combined(with: .opacity)
        case .shrink:
            return .scale(scale: 0.01, anchor: .bottom).combined(with: .opacity)
        case .instant:
            return .identity
        }
    }
}

/// Grows a little, blurs and brightens until it is gone: up in smoke.
private struct DissolveEffect: ViewModifier {
    let amount: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(1 + 0.5 * amount, anchor: .center)
            .offset(y: -18 * amount)
            .blur(radius: 14 * amount)
            .brightness(0.3 * amount)
            .opacity(1 - amount)
    }
}

/// The name that appears above a hovered icon, like in the system Dock.
private struct BarLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background {
                Capsule().fill(.regularMaterial)
            }
            .overlay {
                Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
            .shadow(color: Color.black.opacity(0.18), radius: 6, y: 2)
    }
}

/// Shows an item on its way to a new place. The layout jumps there at once;
/// `x` is animated from the old place, `target` is the new one.
private struct GlideEffect: GeometryEffect {
    var x: CGFloat
    let target: CGFloat

    var animatableData: CGFloat {
        get { x }
        set { x = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: x - target, y: 0))
    }
}

/// Magnifies an icon from its bottom edge while the pointer is over it.
private struct BarMagnify: ViewModifier {
    let active: Bool
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .scaleEffect(active ? scale : 1, anchor: .bottom)
            .animation(.spring(response: 0.26, dampingFraction: 0.7), value: active)
    }
}

private struct BarAppIcon: View {
    let app: DockApp
    let size: CGFloat
    let slot: EdgeInsets
    let dotOffset: CGFloat
    let magnify: Bool
    let interactive: Bool
    let dragOffset: CGFloat
    var lift: CGFloat = 0
    var removing = false
    @Binding var hovered: Bool
    let onDrag: (CGSize) -> Void
    let onDragEnd: () -> Void

    @EnvironmentObject private var apps: DockAppsService
    @EnvironmentObject private var badges: BadgeService
    @EnvironmentObject private var model: TactModel
    @Environment(\.tactStyle) private var style
    @State private var pressed = false
    @State private var launching = false
    @State private var dragging = false
    @State private var dropTargeted = false

    var body: some View {
        let running = apps.isRunning(app)
        DockIcon(image: apps.icon(for: app), key: app.bundleID ?? app.id, name: app.name, size: size, active: hovered, launching: launching)
            .itemBackdrop(style, size: size, inset: size * 0.1, appearance: model.appearance)
            .shelfReflection(style, size: size)
            .scaleEffect(pressed ? 0.9 : 1, anchor: .bottom)
            .offset(y: launching ? -size * 0.18 : 0)
            .modifier(BarMagnify(active: (hovered && magnify) || dropTargeted || dragging, scale: BarMetrics.magnification))
            .shadow(color: .black.opacity(dragging ? 0.35 : 0), radius: 10, y: 4)
            .overlay(alignment: .topTrailing) {
                if let label = badges.label(forAppAt: app.url.standardizedFileURL.path) {
                    BadgeDot(label: label, size: max(14, size * 0.34))
                        .offset(x: size * 0.08, y: -size * 0.04)
                        .modifier(BarMagnify(active: hovered && magnify, scale: BarMetrics.magnification))
                }
            }
            .overlay(alignment: .bottom) {
                if running {
                    RunningIndicator(size: size)
                        .offset(y: dotOffset)
                        .transition(.opacity)
                }
            }
            .opacity(removing ? 0.55 : 1)
            .overlay(alignment: .top) {
                if removing {
                    Text("Remove")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                        .fixedSize()
                        .offset(y: -30)
                        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .bottom)))
                }
            }
            .offset(x: dragOffset, y: lift)
            .frame(width: size, height: size)
            .padding(slot)
            .contentShape(Rectangle())
            .zIndex(dragging ? 1 : 0)
            .onHover { hovered = $0 }
            .onTapGesture {
                guard interactive else { return }
                withAnimation(.easeOut(duration: 0.08)) { pressed = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { pressed = false }
                }
                if !running { bounce() }
                apps.open(app)
            }
            .overlay {
                if interactive {
                    DockMenuAnchor(
                        // The icon stays magnified while its menu is open.
                        iconTopOffset: -slot.top + (magnify ? size * (BarMetrics.magnification - 1) : 0),
                        iconLeading: slot.leading,
                        makeMenu: { appMenu() }
                    )
                }
            }
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .global)
                    .onChanged { value in
                        // Also in the Tact window's preview: rearranging there moves the real Dock.
                        guard app.isPinned else { return }
                        if !dragging { withAnimation(.easeOut(duration: 0.12)) { dragging = true } }
                        onDrag(value.translation)
                    }
                    .onEnded { _ in
                        withAnimation(.easeOut(duration: 0.15)) { dragging = false }
                        onDragEnd()
                    }
            )
            // Files dropped on an app open with it; an app dropped here joins the Dock.
            .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
                guard interactive else { return false }
                FileDrop.urls(from: providers) { urls in
                    let apps = urls.filter { $0.pathExtension == "app" }
                    let files = urls.filter { $0.pathExtension != "app" }
                    apps.forEach { self.apps.pin(url: $0) }
                    if !files.isEmpty { self.apps.open(files, with: app) }
                }
                return true
            }
            .onChange(of: running) { _, isRunning in
                if isRunning { launching = false }
            }
    }

    /// A gentle hop while an app launches, like the system Dock's bounce.
    private func bounce() {
        launching = true
        withAnimation(.easeInOut(duration: 0.32).repeatCount(5, autoreverses: true)) {
            launching = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) {
            withAnimation(.easeOut(duration: 0.2)) { launching = false }
        }
    }

    /// Like the macOS Dock: the app's windows first, then Options, then Hide and Quit.
    /// Finder lists the folders you open most instead.
    private func appMenu() -> NSMenu {
        let running = apps.isRunning(app)
        let isFinder = app.bundleID == "com.apple.finder"
        let menu = NSMenu.dockMenu(title: app.name)
        if running {
            let windows = apps.windows(of: app)
            if !windows.isEmpty {
                for window in windows.prefix(12) {
                    let item = ClosureMenuItem(window.title) { apps.focus(window, of: app) }
                    item.image = NSImage(systemSymbolName: window.minimized ? "minus.square" : "macwindow", accessibilityDescription: nil)
                    menu.addItem(item)
                }
                menu.addItem(.separator())
            }
        }
        if isFinder {
            menu.addItem(ClosureMenuItem("New Finder Window") {
                apps.openInFinder(FileManager.default.homeDirectoryForCurrentUser)
            })
            menu.addItem(.separator())
            for place in DockAppsService.finderPlaces {
                let item = ClosureMenuItem(place.title) { apps.openInFinder(place.url) }
                item.image = NSImage.menuIcon(forFile: place.url.path)
                menu.addItem(item)
            }
            menu.addItem(.separator())
        } else {
            let options = NSMenu()
            let keep = ClosureMenuItem("Keep in Dock") {
                if apps.isPinned(app) { apps.unpin(app) } else { apps.pin(app) }
            }
            keep.state = apps.isPinned(app) ? .on : .off
            options.addItem(keep)
            options.addItem(ClosureMenuItem("Show in Finder") { apps.showInFinder(app) })
            let optionsItem = NSMenuItem(title: "Options", action: nil, keyEquivalent: "")
            optionsItem.submenu = options
            menu.addItem(optionsItem)
            menu.addItem(.separator())
        }
        if running {
            let hidden = apps.isHidden(app)
            menu.addItem(ClosureMenuItem(hidden ? "Show" : "Hide") { apps.setHidden(app, !hidden) })
            if !isFinder {
                menu.addItem(ClosureMenuItem("Quit") { apps.quit(app) })
                // Held ⌥ turns Quit into Force Quit, like in the macOS Dock.
                let force = ClosureMenuItem("Force Quit") { apps.forceQuit(app) }
                force.isAlternate = true
                force.keyEquivalentModifierMask = .option
                menu.addItem(force)
            }
        } else {
            menu.addItem(ClosureMenuItem("Open") { apps.open(app) })
        }
        return menu
    }

}

private struct BarTrashIcon: View {
    let size: CGFloat
    let slot: EdgeInsets
    let magnify: Bool
    let interactive: Bool
    @Binding var hovered: Bool

    @EnvironmentObject private var apps: DockAppsService
    @EnvironmentObject private var model: TactModel
    @Environment(\.tactStyle) private var style
    @State private var dropTargeted = false

    var body: some View {
        DockIcon(image: apps.trashIcon, key: apps.trashIsFull ? "trash.full" : "trash", name: "Trash", size: size, active: hovered)
            .itemBackdrop(style, size: size, inset: size * 0.1, appearance: model.appearance)
            .shelfReflection(style, size: size)
            .modifier(BarMagnify(active: (hovered && magnify) || dropTargeted, scale: BarMetrics.magnification))
            .padding(slot)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .onTapGesture {
                if interactive { apps.openTrash() }
            }
            // Files dropped here go to the Trash, like in the macOS Dock.
            .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
                guard interactive else { return false }
                FileDrop.urls(from: providers) { urls in apps.moveToTrash(urls) }
                return true
            }
            .overlay {
                if interactive {
                    DockMenuAnchor(
                        // The icon stays magnified while its menu is open.
                        iconTopOffset: -slot.top + (magnify ? size * (BarMetrics.magnification - 1) : 0),
                        iconLeading: slot.leading,
                        makeMenu: {
                            let menu = NSMenu.dockMenu(title: "Trash")
                            menu.addItem(ClosureMenuItem("Open") { apps.openTrash() })
                            return menu
                        }
                    )
                }
            }
    }
}

private struct BarWidgetTile: View {
    let widget: WidgetInstance
    let side: CGFloat
    let width: CGFloat
    let slot: EdgeInsets
    let magnify: Bool
    let selected: Bool
    let live: Bool
    let dragOffset: CGFloat
    @Binding var hovered: Bool
    let action: () -> Void
    let onDrag: (CGFloat) -> Void
    let onDragEnd: () -> Void

    @State private var dragging = false
    @EnvironmentObject private var model: TactModel

    private func widgetMenu() -> NSMenu {
        let menu = NSMenu.dockMenu(title: widget.kind.title)
        menu.addItem(ClosureMenuItem("Open") { action() })
        menu.addItem(ClosureMenuItem(widget.size == .small ? "Make Wide" : "Make Square") {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                model.updateWidget(widget.id) { $0.size = $0.size == .small ? .medium : .small }
            }
        })
        // Swap this widget for another one in the same place.
        let replace = NSMenu()
        for kind in WidgetKind.allCases.filter(\.isAddable).sorted(by: { $0.title < $1.title }) where kind != widget.kind {
            let item = ClosureMenuItem(kind.title) {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                    model.replaceWidget(widget.id, with: kind)
                }
            }
            item.image = NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil)
            replace.addItem(item)
        }
        let replaceItem = NSMenuItem(title: "Replace with", action: nil, keyEquivalent: "")
        replaceItem.submenu = replace
        menu.addItem(replaceItem)
        if widget.kind == .volume {
            // What the tile changes: the whole Mac, Music, Brave …
            let id = widget.id
            menu.addItem(VolumeTargets.menuItem(selected: widget.options.volumeTarget) { target in
                withAnimation(.snappy(duration: 0.25)) {
                    model.updateWidget(id) { $0.options.volumeTarget = target }
                }
            })
        }
        menu.addItem(ClosureMenuItem("Edit in Tact…") {
            StudioState.shared.page = .dock
            model.select(widget.id)
            NSApp.sendAction(#selector(AppDelegate.showEditor(_:)), to: nil, from: nil)
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Remove from Dock") { model.removeWidget(widget.id) })
        return menu
    }

    @Environment(\.tactStyle) private var dockStyle

    var body: some View {
        WidgetView(widget: widget, form: .tile(side))
            .environment(\.liveTile, live)
            // Swapped for another kind: the new one pops in.
            .id(widget.kind)
            .transition(.scale(scale: 0.4).combined(with: .opacity))
            .background {
                if dockStyle.itemLayout == .floating {
                    Color.clear.tactSurface(dockStyle, radius: dockStyle.radius(side * 0.225), appearance: model.appearance)
                }
            }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2.5)
                        .padding(-4)
                }
            }
            .modifier(BarMagnify(active: (hovered && magnify && widget.size == .small) || dragging, scale: dragging ? 1.1 : 1.08))
            .shadow(color: .black.opacity(dragging ? 0.35 : 0), radius: 10, y: 4)
            .offset(x: dragOffset)
            .frame(width: width, height: side)
            .padding(slot)
            .contentShape(Rectangle())
            .zIndex(dragging ? 1 : 0)
            .onHover { hovered = $0 }
            .onTapGesture(perform: action)
            .overlay {
                DockMenuAnchor(
                    iconTopOffset: -slot.top + (magnify && widget.size == .small ? side * 0.08 : 0),
                    iconLeading: slot.leading,
                    makeMenu: { widgetMenu() }
                )
            }
            // Rearranging happens in Tact's Dock page, not on the real Dock.
            .gesture(live ? nil : reorder)
    }

    private var reorder: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                if !dragging { withAnimation(.easeOut(duration: 0.12)) { dragging = true } }
                onDrag(value.translation.width)
            }
            .onEnded { _ in
                withAnimation(.easeOut(duration: 0.15)) { dragging = false }
                onDragEnd()
            }
    }
}

// MARK: - Right-click menus

/// A menu item that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func run() { handler() }
}

/// Opens a menu above an icon on right-click (or ⌃-click), like the macOS Dock.
/// Lets every other click through to the SwiftUI view below.
struct DockMenuAnchor: NSViewRepresentable {
    /// How far above the top of this view the icon's top edge is (negative: below).
    let iconTopOffset: CGFloat
    /// How far in from this view's left edge the icon starts.
    var iconLeading: CGFloat = 0
    let makeMenu: () -> NSMenu

    func makeNSView(context: Context) -> AnchorView {
        let view = AnchorView()
        update(view)
        return view
    }

    func updateNSView(_ view: AnchorView, context: Context) { update(view) }

    private func update(_ view: AnchorView) {
        view.iconTopOffset = iconTopOffset
        view.iconLeading = iconLeading
        view.makeMenu = makeMenu
    }

    final class AnchorView: NSView {
        var iconTopOffset: CGFloat = 0
        var iconLeading: CGFloat = 0
        var makeMenu: (() -> NSMenu)?

        private static func isMenuClick(_ event: NSEvent?) -> Bool {
            guard let event else { return false }
            return event.type == .rightMouseDown
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            Self.isMenuClick(NSApp.currentEvent) ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { open() }

        override func mouseDown(with event: NSEvent) {
            if Self.isMenuClick(event) { open() } else { super.mouseDown(with: event) }
        }

        /// Space between the icon and the menu's bottom edge.
        static let gap: CGFloat = 6
        /// How far in from the icon's left edge the menu starts.
        static let indent: CGFloat = 10

        private func open() {
            guard let menu = makeMenu?(), let window else { return }
            let height = Self.visibleHeight(of: menu)
            // Just above the icon, starting at its left edge and opening to the right.
            let top = isFlipped
                ? bounds.minY - iconTopOffset - Self.gap
                : bounds.maxY + iconTopOffset + Self.gap + height
            let iconLeft = bounds.minX + iconLeading + Self.indent
            let wantedX = window.convertPoint(toScreen: convert(NSPoint(x: iconLeft, y: 0), to: nil)).x
            // macOS doesn't put a menu's edge exactly where it is asked to (menus with
            // icons are indented further), so correct by what it did last time.
            let key = menu.items.contains { $0.image != nil }
            let x = iconLeft - (Self.learnedShift[key] ?? 0)
            // At the right edge of the screen macOS moves the menu in on purpose.
            if wantedX + menu.size.width <= (window.screen?.frame.maxX ?? .greatestFiniteMagnitude) - 4 {
                Self.alignWhenShown(width: menu.size.width, wantedX: wantedX, key: key)
            }
            menu.popUp(positioning: nil, at: NSPoint(x: x, y: top), in: self)
        }

        /// How far macOS moved the last menus from where they were asked to be.
        private static var learnedShift: [Bool: CGFloat] = [:]

        /// As soon as the menu is on screen: checks where it landed, moves it onto
        /// the icon's edge if needed, and remembers the difference for next time.
        private static func alignWhenShown(width: CGFloat, wantedX: CGFloat, key: Bool) {
            var tries = 0
            let timer = Timer(timeInterval: 0.005, repeats: true) { timer in
                MainActor.assumeIsolated {
                    tries += 1
                    guard let found = openMenuFrame(width: width) else {
                        if tries > 40 { timer.invalidate() }
                        return
                    }
                    timer.invalidate()
                    let shift = found.boxMinX - wantedX
                    guard abs(shift) >= 1, abs(shift) < 60 else { return }
                    learnedShift[key, default: 0] += shift
                    if let menuWindow = NSApp.windows.first(where: {
                        $0.isVisible && abs($0.frame.minX - found.window.minX) < 1 && abs($0.frame.width - found.window.width) < 1
                    }) {
                        menuWindow.setFrameOrigin(NSPoint(x: menuWindow.frame.minX - shift, y: menuWindow.frame.minY))
                    }
                }
            }
            // Common modes: the timer also runs while the menu tracks the pointer.
            RunLoop.main.add(timer, forMode: .common)
        }

        /// The visible box of Tact's open menu, from the window list. Cards share the
        /// menu level, so the window is picked by the menu's width; a transparent
        /// margin around the box (for its shadow) is left out.
        private static func openMenuFrame(width: CGFloat) -> (window: CGRect, boxMinX: CGFloat)? {
            let pid = ProcessInfo.processInfo.processIdentifier
            let level = Int(CGWindowLevelForKey(.popUpMenuWindow))
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
            for info in list {
                guard (info[kCGWindowOwnerPID as String] as? Int32) == pid,
                      (info[kCGWindowLayer as String] as? Int) == level,
                      let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                      let rect = CGRect(dictionaryRepresentation: bounds),
                      rect.width >= width - 2, rect.width <= width + 80 else { continue }
                return (rect, rect.minX + max(0, (rect.width - width) / 2))
            }
            return nil
        }

        /// The menu's height as drawn. NSMenu counts ⌥ alternates (Force Quit) as rows
        /// of their own, although they share the row of the item before them, which
        /// made menus of running apps sit one row higher.
        private static func visibleHeight(of menu: NSMenu) -> CGFloat {
            let alternates = menu.items.enumerated()
                .filter { $0.element.isAlternate }
                .map { (index: $0.offset, item: $0.element) }
            for entry in alternates.reversed() { menu.removeItem(at: entry.index) }
            let height = menu.size.height
            for entry in alternates { menu.insertItem(entry.item, at: entry.index) }
            return height
        }
    }
}

extension NSMenu {
    /// A Dock menu with its name as a grey first line.
    static func dockMenu(title: String) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
        menu.addItem(.separator())
        return menu
    }
}

extension NSImage {
    /// A file's icon at menu size.
    static func menuIcon(forFile path: String) -> NSImage {
        let icon = (NSWorkspace.shared.icon(forFile: path).copy() as? NSImage) ?? NSImage()
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }
}

// MARK: - Downloads stack

private struct BarStackIcon: View {
    let size: CGFloat
    let slot: EdgeInsets
    let magnify: Bool
    let interactive: Bool
    var dragOffset: CGFloat = 0
    @Binding var hovered: Bool
    let action: () -> Void
    var onDrag: (CGFloat) -> Void = { _ in }
    var onDragEnd: () -> Void = {}

    @State private var dragging = false

    private static let folderIcon = NSWorkspace.shared.icon(forFile: DockAppsService.downloadsURL.path)

    @EnvironmentObject private var apps: DockAppsService

    /// The newest files, a click opens one; the folder itself opens with a plain click.
    private func downloadsMenu() -> NSMenu {
        let menu = NSMenu.dockMenu(title: "Downloads")
        let files = apps.newestDownloads(limit: 10)
        if files.isEmpty {
            let empty = NSMenuItem(title: "Nothing here yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for url in files {
            let item = ClosureMenuItem(Fmt.truncate(url.lastPathComponent, to: 42)) { NSWorkspace.shared.open(url) }
            item.image = NSImage.menuIcon(forFile: url.path)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Open in Finder") { apps.openInFinder(DockAppsService.downloadsURL) })
        return menu
    }

    @EnvironmentObject private var model: TactModel
    @Environment(\.tactStyle) private var style

    var body: some View {
        DockIcon(image: Self.folderIcon, key: "downloads", name: "Downloads", size: size, active: hovered)
            .itemBackdrop(style, size: size, inset: size * 0.1, appearance: model.appearance)
            .shelfReflection(style, size: size)
            .modifier(BarMagnify(active: (hovered && magnify) || dragging, scale: BarMetrics.magnification))
            .shadow(color: .black.opacity(dragging ? 0.35 : 0), radius: 10, y: 4)
            .offset(x: dragOffset)
            .padding(slot)
            .contentShape(Rectangle())
            .zIndex(dragging ? 1 : 0)
            .onHover { hovered = $0 }
            .onTapGesture { if interactive { action() } }
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .global)
                    .onChanged { value in
                        if !dragging { withAnimation(.easeOut(duration: 0.12)) { dragging = true } }
                        onDrag(value.translation.width)
                    }
                    .onEnded { _ in
                        withAnimation(.easeOut(duration: 0.15)) { dragging = false }
                        onDragEnd()
                    }
            )
            .overlay {
                if interactive {
                    DockMenuAnchor(
                        // The icon stays magnified while its menu is open.
                        iconTopOffset: -slot.top + (magnify ? size * (BarMetrics.magnification - 1) : 0),
                        iconLeading: slot.leading,
                        makeMenu: { downloadsMenu() }
                    )
                }
            }
    }
}

/// Reads file URLs from a drop.
enum FileDrop {
    static func urls(from providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            MainActor.assumeIsolated { completion(urls) }
        }
    }
}

/// The screen the Tact Dock is on.
@MainActor
enum BarScreen {
    /// The screen chosen by following the pointer ("pointer" setting).
    static var followed: NSScreen?
    /// While a video is recorded (demo mode): the display it is recorded on.
    static var demoDisplayID: CGDirectDisplayID?

    /// Where the desktop things live (widgets, clock, ambience): the main screen, or
    /// while a video is recorded, the recording display.
    static var home: NSScreen? {
        if let id = demoDisplayID, let screen = NSScreen.screens.first(where: { $0.displayID == id }) {
            return screen
        }
        return NSScreen.screens.first
    }

    /// How far desktop things move to sit on the recording display in the same place
    /// as on the main screen. Zero outside of recordings.
    static var homeOffset: CGVector {
        guard let home, let main = NSScreen.screens.first, home != main else { return .zero }
        return CGVector(dx: home.frame.minX - main.frame.minX, dy: home.frame.minY - main.frame.minY)
    }

    static var current: NSScreen? {
        let setting = TactModel.shared.config.dock.barScreen
        let screens = NSScreen.screens
        if let id = demoDisplayID, let screen = screens.first(where: { $0.displayID == id }) {
            return screen
        }
        switch setting {
        case "main":
            return screens.first
        case "pointer":
            if let followed, screens.contains(followed) { return followed }
            return screens.first
        default:
            return screens.first { $0.localizedName == setting } ?? screens.first
        }
    }
}
