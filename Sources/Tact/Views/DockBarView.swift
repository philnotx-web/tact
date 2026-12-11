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
        var entries: [BarEntry] = apps.slots.map { slot in
            switch slot {
            case .app(let app): return .app(app)
            case .spacer(let n): return .spacer(n)
            }
        }
        let widgets = model.widgets(on: .dock)
        if !widgets.isEmpty {
            entries.append(.separator(1))
            entries += widgets.map { .widget($0) }
        }
        if model.config.dock.barShowsDownloads || model.config.dock.barShowsTrash {
            entries.append(.separator(2))
        }
        if model.config.dock.barShowsDownloads { entries.append(.stack) }
        if model.config.dock.barShowsTrash { entries.append(.trash) }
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
    /// Only for the live bar.
    var visibility: BarVisibility? = nil
    var onWidgetTap: (WidgetInstance) -> Void = { _ in }
    var onStackTap: () -> Void = {}

    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var apps: DockAppsService
    @State private var hoveredID: String?
    /// The widget being dragged, how far, and how much of that already became moves.
    @State private var dragID: UUID?
    @State private var dragTranslation: CGFloat = 0
    @State private var dragConsumed: CGFloat = 0
    /// The app icon being dragged.
    @State private var appDragID: String?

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
        let shown = visibility?.shown ?? true
        let animation = model.config.dock.barAnimation
        HStack(alignment: .top, spacing: 0) {
            ForEach(layout.entries) { entry in
                item(entry, metrics: metrics)
                    .anchorPreference(key: BarItemFrameKey.self, value: .bounds) { [entry.id: $0] }
            }
        }
        .padding(.horizontal, metrics.padding - metrics.spacing / 2)
        .frame(width: metrics.contentSize.width, height: metrics.glassHeight + metrics.gap, alignment: .top)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                // Nearly invisible, so the strip below the glass still takes the pointer.
                Color.black.opacity(0.012)
                Color.clear
                    .tactSurface(style, radius: style.radius(metrics.icon * 0.32 + metrics.padding * 0.6), appearance: model.appearance)
                    .frame(height: metrics.glassHeight)
            }
        }
        .overlayPreferenceValue(BarItemFrameKey.self) { frames in
            GeometryReader { geo in
                if let id = hoveredID, let anchor = frames[id], let title = title(for: id, in: layout.entries) {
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
        .animation(.easeOut(duration: 0.12), value: hoveredID)
        .modifier(BarAppear(shown: shown, style: animation, travel: metrics.glassHeight + metrics.gap + 12))
        .animation((visibility?.animated ?? true) ? BarAppear.animation(animation, showing: shown) : nil, value: shown)
        .padding(.horizontal, metrics.margin)
        .padding(.top, metrics.margin + metrics.headroom)
        .onChange(of: shown) { _, value in
            if !value { hoveredID = nil }
        }
        .onChange(of: visibility?.pointerInside ?? true) { _, inside in
            // The panel stops taking the pointer outside the bar, so no exit event arrives.
            if !inside { hoveredID = nil }
        }
    }

    @ViewBuilder
    private func item(_ entry: BarEntry, metrics: BarMetrics) -> some View {
        switch entry {
        case .app(let app):
            BarAppIcon(
                app: app,
                size: metrics.icon,
                slot: metrics.slot,
                dotOffset: metrics.padding * 0.58,
                magnify: model.config.dock.magnify,
                interactive: mode == .live,
                dragOffset: appDragID == app.id ? dragTranslation - dragConsumed : 0,
                hovered: hoverBinding(entry.id),
                onDrag: { translation in appDragChanged(app, translation, metrics: metrics) },
                onDragEnd: { appDragEnded() }
            )
        case .spacer:
            Color.clear
                .frame(width: entry.width(icon: metrics.icon), height: metrics.icon)
                .padding(metrics.slot)
        case .separator:
            Rectangle()
                .fill(Color.primary.opacity(0.22))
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
                dragOffset: dragID == widget.id ? dragTranslation - dragConsumed : 0,
                hovered: hoverBinding(entry.id),
                action: {
                    if mode == .live { onWidgetTap(widget) } else { model.select(widget.id) }
                },
                onDrag: { translation in dragChanged(widget, translation, metrics: metrics) },
                onDragEnd: { dragEnded() }
            )
        case .stack:
            BarStackIcon(
                size: metrics.icon,
                slot: metrics.slot,
                magnify: model.config.dock.magnify,
                interactive: mode == .live,
                hovered: hoverBinding(entry.id),
                action: onStackTap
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

    // MARK: Reordering widgets

    /// Follows the pointer; once the tile is past half of its neighbour, they swap.
    private func dragChanged(_ widget: WidgetInstance, _ translation: CGFloat, metrics: BarMetrics) {
        if dragID != widget.id {
            dragID = widget.id
            dragConsumed = 0
            visibility?.setDragging(true)
            hoveredID = nil
        }
        dragTranslation = translation
        let widgets = model.widgets(on: .dock)
        guard let index = widgets.firstIndex(where: { $0.id == widget.id }) else { return }
        let offset = translation - dragConsumed
        func width(_ w: WidgetInstance) -> CGFloat { BarEntry.widget(w).width(icon: metrics.icon) + metrics.spacing }
        if offset > 0, index + 1 < widgets.count, offset > width(widgets[index + 1]) / 2 {
            dragConsumed += width(widgets[index + 1])
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { model.moveVisibleWidget(widget.id, by: 1) }
            Haptics.play(model.config.general.hapticSnap)
        } else if offset < 0, index > 0, -offset > width(widgets[index - 1]) / 2 {
            dragConsumed -= width(widgets[index - 1])
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { model.moveVisibleWidget(widget.id, by: -1) }
            Haptics.play(model.config.general.hapticSnap)
        }
    }

    /// Pinned apps (and gaps) after Finder, in Dock order: the ones you can reorder.
    private var reorderableSlots: [DockSlot] {
        apps.slots.dropFirst().filter { slot in
            if case .app(let app) = slot { return app.isPinned }
            return true
        }
    }

    private func appDragChanged(_ app: DockApp, _ translation: CGFloat, metrics: BarMetrics) {
        guard app.isPinned, app.bundleID != "com.apple.finder" else { return }
        if appDragID != app.id {
            appDragID = app.id
            dragConsumed = 0
            visibility?.setDragging(true)
            hoveredID = nil
        }
        dragTranslation = translation
        let slots = reorderableSlots
        guard let index = slots.firstIndex(where: { if case .app(let a) = $0 { return a.id == app.id }; return false }) else { return }
        func width(_ slot: DockSlot) -> CGFloat {
            switch slot {
            case .app: return metrics.icon + metrics.spacing
            case .spacer(let n): return BarEntry.spacer(n).width(icon: metrics.icon) + metrics.spacing
            }
        }
        let offset = translation - dragConsumed
        if offset > 0, index + 1 < slots.count, offset > width(slots[index + 1]) / 2 {
            dragConsumed += width(slots[index + 1])
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { apps.movePinned(app, by: 1) }
            Haptics.play(model.config.general.hapticSnap)
        } else if offset < 0, index > 0, -offset > width(slots[index - 1]) / 2 {
            dragConsumed -= width(slots[index - 1])
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { apps.movePinned(app, by: -1) }
            Haptics.play(model.config.general.hapticSnap)
        }
    }

    private func appDragEnded() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            dragTranslation = 0
            dragConsumed = 0
        }
        appDragID = nil
        visibility?.setDragging(false)
    }

    private func dragEnded() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            dragTranslation = 0
            dragConsumed = 0
        }
        dragID = nil
        visibility?.setDragging(false)
    }

    private func hoverBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { hoveredID == id },
            set: { value in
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
    @Binding var hovered: Bool
    let onDrag: (CGFloat) -> Void
    let onDragEnd: () -> Void

    @EnvironmentObject private var apps: DockAppsService
    @EnvironmentObject private var badges: BadgeService
    @State private var pressed = false
    @State private var launching = false
    @State private var dragging = false
    @State private var dropTargeted = false

    var body: some View {
        let running = apps.isRunning(app)
        Image(nsImage: apps.icon(for: app))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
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
                    Circle()
                        .fill(Color.primary.opacity(0.75))
                        .frame(width: 4, height: 4)
                        .offset(y: dotOffset)
                }
            }
            .offset(x: dragOffset)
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
                        iconTopOffset: -slot.top + (magnify ? size * (BarMetrics.magnification - 1) : 0),
                        willOpen: { hovered = false },
                        makeMenu: { appMenu() }
                    )
                }
            }
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .global)
                    .onChanged { value in
                        guard interactive, app.isPinned else { return }
                        if !dragging { withAnimation(.easeOut(duration: 0.12)) { dragging = true } }
                        onDrag(value.translation.width)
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

    /// Like the macOS Dock: the app's windows, Keep in Dock, show or hide,
    /// Show in Finder, then Quit or Open.
    private func appMenu() -> NSMenu {
        let running = apps.isRunning(app)
        let menu = NSMenu()
        menu.autoenablesItems = false
        let title = NSMenuItem(title: app.name, action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        if running {
            let windows = apps.windows(of: app)
            if !windows.isEmpty {
                menu.addItem(.separator())
                for window in windows.prefix(12) {
                    let item = ClosureMenuItem(window.title) { apps.focus(window, of: app) }
                    item.image = NSImage(systemSymbolName: window.minimized ? "minus.square" : "macwindow", accessibilityDescription: nil)
                    menu.addItem(item)
                }
            }
        }
        menu.addItem(.separator())
        if app.bundleID != "com.apple.finder" {
            if apps.isPinned(app) {
                menu.addItem(ClosureMenuItem("Remove from Dock") { apps.unpin(app) })
            } else {
                menu.addItem(ClosureMenuItem("Keep in Dock") { apps.pin(app) })
            }
        }
        if running {
            let hidden = apps.isHidden(app)
            menu.addItem(ClosureMenuItem(hidden ? "Show" : "Hide") { apps.setHidden(app, !hidden) })
        }
        menu.addItem(ClosureMenuItem("Show in Finder") { apps.showInFinder(app) })
        menu.addItem(.separator())
        if running {
            if app.bundleID != "com.apple.finder" {
                menu.addItem(ClosureMenuItem("Quit") { apps.quit(app) })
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
    @State private var dropTargeted = false

    var body: some View {
        Image(nsImage: apps.trashIcon)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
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
                        iconTopOffset: -slot.top + (magnify ? size * (BarMetrics.magnification - 1) : 0),
                        willOpen: { hovered = false },
                        makeMenu: {
                            let menu = NSMenu()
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
    let dragOffset: CGFloat
    @Binding var hovered: Bool
    let action: () -> Void
    let onDrag: (CGFloat) -> Void
    let onDragEnd: () -> Void

    @State private var dragging = false
    @EnvironmentObject private var model: TactModel

    private func widgetMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let title = NSMenuItem(title: widget.kind.title, action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Open") { action() })
        menu.addItem(ClosureMenuItem(widget.size == .small ? "Make Wide" : "Make Square") {
            model.updateWidget(widget.id) { $0.size = $0.size == .small ? .medium : .small }
        })
        menu.addItem(ClosureMenuItem("Edit in Tact…") {
            StudioState.shared.page = .dock
            model.select(widget.id)
            NSApp.sendAction(#selector(AppDelegate.showEditor(_:)), to: nil, from: nil)
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Remove from Dock") { model.removeWidget(widget.id) })
        return menu
    }

    var body: some View {
        WidgetView(widget: widget, form: .tile(side))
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
                    iconTopOffset: -slot.top,
                    willOpen: { hovered = false },
                    makeMenu: { widgetMenu() }
                )
            }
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
    let willOpen: () -> Void
    let makeMenu: () -> NSMenu

    func makeNSView(context: Context) -> AnchorView {
        let view = AnchorView()
        update(view)
        return view
    }

    func updateNSView(_ view: AnchorView, context: Context) { update(view) }

    private func update(_ view: AnchorView) {
        view.iconTopOffset = iconTopOffset
        view.willOpen = willOpen
        view.makeMenu = makeMenu
    }

    final class AnchorView: NSView {
        var iconTopOffset: CGFloat = 0
        var willOpen: (() -> Void)?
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

        private func open() {
            guard let menu = makeMenu?() else { return }
            willOpen?()
            let size = menu.size
            // popUp places the menu's top-left corner; its bottom sits 8 pt above the icon.
            let top = (isFlipped ? bounds.minY - iconTopOffset - 8 : bounds.maxY + iconTopOffset + 8 + size.height)
            menu.popUp(positioning: nil, at: NSPoint(x: bounds.midX - size.width / 2, y: top), in: self)
        }
    }
}

// MARK: - Downloads stack

private struct BarStackIcon: View {
    let size: CGFloat
    let slot: EdgeInsets
    let magnify: Bool
    let interactive: Bool
    @Binding var hovered: Bool
    let action: () -> Void

    private static let folderIcon = NSWorkspace.shared.icon(forFile: DockAppsService.downloadsURL.path)

    var body: some View {
        Image(nsImage: Self.folderIcon)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .modifier(BarMagnify(active: hovered && magnify, scale: BarMetrics.magnification))
            .padding(slot)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .onTapGesture { if interactive { action() } }
            .overlay {
                if interactive {
                    DockMenuAnchor(
                        iconTopOffset: -slot.top + (magnify ? size * (BarMetrics.magnification - 1) : 0),
                        willOpen: { hovered = false },
                        makeMenu: {
                            let menu = NSMenu()
                            menu.addItem(ClosureMenuItem("Open Downloads") {
                                NSWorkspace.shared.open(DockAppsService.downloadsURL)
                            })
                            return menu
                        }
                    )
                }
            }
    }
}

/// The newest downloads as a grid. Click opens a file, drag takes it out.
struct DownloadsCard: View {
    @EnvironmentObject private var apps: DockAppsService
    @State private var files: [URL] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Downloads").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button("Open in Finder") { NSWorkspace.shared.open(DockAppsService.downloadsURL) }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
            if files.isEmpty {
                Text("Nothing here yet.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 6), count: 3), spacing: 10) {
                    ForEach(files, id: \.self) { url in
                        VStack(spacing: 4) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable()
                                .frame(width: 44, height: 44)
                            Text(url.lastPathComponent)
                                .font(.system(size: 10.5))
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(width: 74)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { NSWorkspace.shared.open(url) }
                        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
                        .help(url.lastPathComponent)
                    }
                }
            }
        }
        .padding(16)
        .onAppear { files = apps.newestDownloads(limit: 12) }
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

    static var current: NSScreen? {
        let setting = TactModel.shared.config.dock.barScreen
        let screens = NSScreen.screens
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
