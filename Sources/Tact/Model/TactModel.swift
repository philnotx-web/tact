import SwiftUI
import Combine

enum EditorRoute: Hashable {
    case segment(Surface)
    case general(GeneralPage)
}

enum GeneralPage: String, CaseIterable, Identifiable {
    case appearance, fonts, themes, scenes, haptics, shortcuts, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appearance: return "Appearance"
        case .fonts: return "Fonts"
        case .themes: return "Themes"
        case .scenes: return "Scenes"
        case .haptics: return "Haptics"
        case .shortcuts: return "Shortcuts"
        case .system: return "System"
        }
    }

    var symbol: String {
        switch self {
        case .appearance: return "paintpalette"
        case .fonts: return "textformat"
        case .themes: return "circle.lefthalf.filled"
        case .scenes: return "square.stack.3d.up"
        case .haptics: return "hand.tap"
        case .shortcuts: return "command"
        case .system: return "gearshape"
        }
    }
}

/// Which level the inspector edits.
enum InspectorLevel: Hashable {
    case global, segment, widget
}

/// A level in the style inheritance chain.
enum StyleScope: Hashable {
    case global
    case segment(Surface)
    case widget(UUID)

    var widgetID: UUID? {
        if case .widget(let id) = self { return id }
        return nil
    }
}

/// Layout constants shared by views and window controllers.
enum Layout {
    /// Transparent margin around panels so shadows aren't clipped.
    static let panelMargin: CGFloat = 18
    static let cardMargin: CGFloat = 22
    static let cardWidth: CGFloat = 300
}

/// Geometry of the Dock shelf. Shared by the SwiftUI view and the panel controller
/// so both agree on every point.
struct ShelfMetrics: Equatable {
    var side: CGFloat
    var spacing: CGFloat
    var padding: CGFloat
    var margin: CGFloat
    var headroom: CGFloat
    var widths: [CGFloat]

    static func wideWidth(_ side: CGFloat) -> CGFloat { (side * 2.6).rounded() }

    var contentSize: CGSize {
        let tiles = widths.reduce(0, +)
        let gaps = spacing * CGFloat(max(widths.count - 1, 0))
        return CGSize(width: padding * 2 + tiles + gaps, height: side + padding * 2)
    }

    var panelSize: CGSize {
        CGSize(width: contentSize.width + margin * 2, height: contentSize.height + margin * 2 + headroom)
    }

    /// Horizontal offset of tile `index`, measured from the left edge of the shelf body.
    func tileOffset(_ index: Int) -> CGFloat {
        padding + widths.prefix(index).reduce(0, +) + spacing * CGFloat(index)
    }
}

@MainActor
final class TactModel: ObservableObject {
    static let shared = TactModel()

    @Published var config: TactConfig
    @Published var route: EditorRoute = .segment(.dock) {
        didSet { routeDidChange() }
    }
    @Published var selectedWidgetID: UUID?
    @Published var inspectorLevel: InspectorLevel = .segment
    /// Temporarily hides every Tact surface (⌃⌥⌘T).
    @Published var isHidden = false

    let storageURL: URL
    var supportDirectory: URL { storageURL.deletingLastPathComponent() }

    private var cancellables = Set<AnyCancellable>()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("Tact", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        storageURL = directory.appendingPathComponent("config.json")

        if let data = try? Data(contentsOf: storageURL),
           let decoded = try? JSONDecoder().decode(TactConfig.self, from: data) {
            config = decoded
        } else {
            // A file that can't be read is kept: the defaults would write over it.
            if FileManager.default.fileExists(atPath: storageURL.path) {
                let kept = directory.appendingPathComponent("config.unreadable.json")
                try? FileManager.default.removeItem(at: kept)
                try? FileManager.default.copyItem(at: storageURL, to: kept)
            }
            config = TactConfig.makeDefault()
        }
        normalize()
        let adopted = adoptWallpaperClockWidgets()

        $config
            .dropFirst()
            .debounce(for: .milliseconds(400), scheduler: DispatchQueue.main)
            .sink { [weak self] value in self?.save(value) }
            .store(in: &cancellables)
        if adopted { save(config) }
    }

    private func normalize() {
        if config.scenes.isEmpty {
            config.scenes = TactScene.defaults()
        }
        if !config.scenes.contains(where: { $0.id == config.activeSceneID }) {
            config.activeSceneID = config.scenes[0].id
        }
    }

    private func save(_ value: TactConfig) {
        // Recording videos never touches your settings file.
        if DemoStage.isOn { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }

    // MARK: Scenes

    var activeSceneIndex: Int {
        config.scenes.firstIndex(where: { $0.id == config.activeSceneID }) ?? 0
    }

    var activeScene: TactScene {
        guard config.scenes.indices.contains(activeSceneIndex) else {
            return TactScene(name: "Empty", symbol: "circle", widgets: [])
        }
        return config.scenes[activeSceneIndex]
    }

    func activateScene(_ id: UUID) {
        guard config.activeSceneID != id, config.scenes.contains(where: { $0.id == id }) else { return }
        config.activeSceneID = id
        selectedWidgetID = nil
        if inspectorLevel == .widget { inspectorLevel = .segment }
        Haptics.play(config.general.hapticSurface)
    }

    func activateNextScene() {
        guard !config.scenes.isEmpty else { return }
        let next = (activeSceneIndex + 1) % config.scenes.count
        activateScene(config.scenes[next].id)
    }

    func addScene() {
        let scene = TactScene(name: "Scene \(config.scenes.count + 1)", symbol: "sparkles", widgets: [])
        config.scenes.append(scene)
        activateScene(scene.id)
    }

    func duplicateScene(_ id: UUID) {
        guard let original = config.scenes.first(where: { $0.id == id }) else { return }
        var copy = original
        copy.id = UUID()
        copy.name = original.name + " Copy"
        copy.widgets = original.widgets.map { (widget: WidgetInstance) -> WidgetInstance in
            var w = widget
            w.id = UUID()
            return w
        }
        config.scenes.append(copy)
        activateScene(copy.id)
    }

    func deleteScene(_ id: UUID) {
        guard config.scenes.count > 1 else { return }
        var c = config
        c.scenes.removeAll { $0.id == id }
        if c.activeSceneID == id { c.activeSceneID = c.scenes[0].id }
        config = c
        select(nil)
    }

    func renameScene(_ id: UUID, to name: String) {
        guard let i = config.scenes.firstIndex(where: { $0.id == id }) else { return }
        config.scenes[i].name = name
    }

    func setSceneSymbol(_ id: UUID, to symbol: String) {
        guard let i = config.scenes.firstIndex(where: { $0.id == id }) else { return }
        config.scenes[i].symbol = symbol
    }

    // MARK: Widgets

    func widgets(on surface: Surface, includeDisabled: Bool = false) -> [WidgetInstance] {
        activeScene.widgets.filter { $0.surface == surface && (includeDisabled || $0.isEnabled) }
    }

    func widget(id: UUID?) -> WidgetInstance? {
        guard let id else { return nil }
        return activeScene.widgets.first { $0.id == id }
    }

    func updateWidget(_ id: UUID, _ change: (inout WidgetInstance) -> Void) {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s),
              let i = config.scenes[s].widgets.firstIndex(where: { $0.id == id }) else { return }
        var widget = config.scenes[s].widgets[i]
        change(&widget)
        if widget != config.scenes[s].widgets[i] {
            config.scenes[s].widgets[i] = widget
        }
    }

    @discardableResult
    func addWidget(_ kind: WidgetKind, to surface: Surface) -> UUID {
        let wide = (surface != .menuBar && (kind == .nowPlaying || kind == .lyrics)) || (surface == .desktop && kind.isFreestanding)
        let size: WidgetSize = wide ? .medium : .small
        let widget = WidgetInstance(kind: kind, surface: surface, size: size)
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s) else { return widget.id }
        config.scenes[s].widgets.append(widget)
        select(widget.id)
        return widget.id
    }

    func removeWidget(_ id: UUID) {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s) else { return }
        config.scenes[s].widgets.removeAll { $0.id == id }
        if selectedWidgetID == id { select(nil) }
    }

    /// Moves a widget left/right (or up/down) among the widgets of the same surface.
    func moveWidget(_ id: UUID, by offset: Int) {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s) else { return }
        var list = config.scenes[s].widgets
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        let surface = list[i].surface
        let sameSurface = list.indices.filter { list[$0].surface == surface }
        guard let position = sameSurface.firstIndex(of: i) else { return }
        let target = position + offset
        guard sameSurface.indices.contains(target) else { return }
        list.swapAt(i, sameSurface[target])
        config.scenes[s].widgets = list
    }

    /// Moves a widget past its visible neighbour (hidden widgets are skipped).
    func moveVisibleWidget(_ id: UUID, by offset: Int) {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s), offset != 0 else { return }
        var list = config.scenes[s].widgets
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        let surface = list[i].surface
        let visible = list.indices.filter { list[$0].surface == surface && list[$0].isEnabled }
        guard let position = visible.firstIndex(of: i), visible.indices.contains(position + offset) else { return }
        list.swapAt(i, visible[position + offset])
        config.scenes[s].widgets = list
    }

    /// Swaps a widget for another kind in the same place, keeping its size and look.
    func replaceWidget(_ id: UUID, with kind: WidgetKind) {
        updateWidget(id) { widget in
            widget.kind = kind
            widget.options = WidgetOptions()
        }
    }

    /// Dock: puts a widget right after the item `anchor` (nil: with the other widgets
    /// after the apps), in front of or behind the widgets already there.
    func placeDockWidget(_ id: UUID, after anchor: String?, first: Bool) {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s) else { return }
        var list = config.scenes[s].widgets
        guard let from = list.firstIndex(where: { $0.id == id }) else { return }
        var widget = list.remove(at: from)
        widget.dockAnchor = anchor
        let peers = list.indices.filter { list[$0].surface == .dock && list[$0].dockAnchor == anchor }
        let endOfDock = list.lastIndex(where: { $0.surface == .dock }).map { $0 + 1 } ?? list.count
        let index = first ? (peers.first ?? endOfDock) : (peers.last.map { $0 + 1 } ?? endOfDock)
        list.insert(widget, at: index)
        config.scenes[s].widgets = list
    }

    /// Dock: puts a widget right before or after another one, in that one's place.
    func placeDockWidget(_ id: UUID, besides other: UUID, before: Bool) {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s), id != other else { return }
        var list = config.scenes[s].widgets
        guard let from = list.firstIndex(where: { $0.id == id }) else { return }
        var widget = list.remove(at: from)
        guard let target = list.firstIndex(where: { $0.id == other }) else { return }
        widget.dockAnchor = list[target].dockAnchor
        list.insert(widget, at: before ? target : target + 1)
        config.scenes[s].widgets = list
    }

    /// Adds a widget to the Dock at a given place among its widgets.
    @discardableResult
    func insertDockWidget(_ kind: WidgetKind, size: WidgetSize = .small, after anchor: String?, at position: Int) -> UUID {
        var widget = WidgetInstance(kind: kind, surface: .dock, size: size)
        widget.dockAnchor = anchor
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s) else { return widget.id }
        var list = config.scenes[s].widgets
        let dock = list.indices.filter { list[$0].surface == .dock }
        let index = position < dock.count ? dock[max(position, 0)] : (dock.last.map { $0 + 1 } ?? list.count)
        list.insert(widget, at: index)
        config.scenes[s].widgets = list
        return widget.id
    }

    /// Puts a widget where another one is (drag and drop in the Tact window).
    func moveWidget(_ id: UUID, onto target: UUID) {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s), id != target else { return }
        var list = config.scenes[s].widgets
        guard let from = list.firstIndex(where: { $0.id == id }),
              let to = list.firstIndex(where: { $0.id == target }) else { return }
        let item = list.remove(at: from)
        list.insert(item, at: to)
        config.scenes[s].widgets = list
    }

    func resetDesktopLayout() {
        let s = activeSceneIndex
        guard config.scenes.indices.contains(s) else { return }
        var scene = config.scenes[s]
        for i in scene.widgets.indices where scene.widgets[i].surface == .desktop {
            scene.widgets[i].origin = nil
        }
        config.scenes[s] = scene
    }

    // MARK: Selection and inspector

    /// The segment the editor is looking at.
    var currentSurface: Surface {
        switch route {
        case .segment(let surface): return surface
        case .general: return widget(id: selectedWidgetID)?.surface ?? .dock
        }
    }

    var inspectorScope: StyleScope {
        switch inspectorLevel {
        case .global:
            return .global
        case .segment:
            return .segment(currentSurface)
        case .widget:
            if let id = selectedWidgetID, widget(id: id) != nil { return .widget(id) }
            return .segment(currentSurface)
        }
    }

    func select(_ id: UUID?) {
        selectedWidgetID = id
        if id != nil {
            inspectorLevel = .widget
        } else if inspectorLevel == .widget {
            inspectorLevel = .segment
        }
    }

    private func routeDidChange() {
        if case .segment(let surface) = route,
           let selected = widget(id: selectedWidgetID),
           selected.surface != surface {
            selectedWidgetID = nil
            if inspectorLevel == .widget { inspectorLevel = .segment }
        }
    }

    // MARK: Styles

    var appearance: AppearanceMode { config.general.appearance }

    func overrides(for scope: StyleScope) -> StyleOverrides {
        switch scope {
        case .global: return config.globalStyle
        case .segment(let surface): return config.segmentStyles[surface]
        case .widget(let id): return widget(id: id)?.style ?? StyleOverrides()
        }
    }

    /// Dresses a scope in a whole look. "Everything" means it: the Dock, the desktop, the
    /// menu bar and single widgets give up looks of their own.
    func dress(_ scope: StyleScope, in look: StyleOverrides) {
        guard scope == .global else { return setOverrides(look, for: scope) }
        var c = config
        c.globalStyle = look
        c.eachOwnStyle { $0 = StyleOverrides() }
        config = c
    }

    /// Under "Everything" a theme is the base. A single place takes it with every setting,
    /// so nothing of the common look shows through, and "macOS" can be picked there too.
    func dress(_ scope: StyleScope, in preset: ThemePreset) {
        dress(scope, in: scope == .global ? preset.overrides : StyleOverrides(preset.resolved))
    }

    /// Whether a scope shows a theme just as it is, picked there or taken from above.
    func scope(_ scope: StyleScope, wears preset: ThemePreset) -> Bool {
        StyleOverrides(preset.resolved).applied(to: inheritedStyle(for: scope)) == resolvedStyle(for: scope)
    }

    /// Changes single settings of a scope. Under "Everything" they reach every place, also
    /// where another value was picked; all other settings of those places stay.
    func change(_ scope: StyleScope, _ edits: (inout StyleOverrides) -> Void, clearing: (inout StyleOverrides) -> Void) {
        var o = overrides(for: scope)
        edits(&o)
        guard scope == .global else { return setOverrides(o, for: scope) }
        var c = config
        c.globalStyle = o
        c.eachOwnStyle(clearing)
        config = c
    }

    func change<Value>(_ scope: StyleScope, _ field: WritableKeyPath<StyleOverrides, Value?>, to value: Value?) {
        change(scope, { $0[keyPath: field] = value }, clearing: { $0[keyPath: field] = nil })
    }

    /// Whether some place looks different from "Everything".
    var hasOwnStyles: Bool {
        var found = false
        var c = config
        c.eachOwnStyle { if !$0.isEmpty { found = true } }
        return found
    }

    func setOverrides(_ overrides: StyleOverrides, for scope: StyleScope) {
        switch scope {
        case .global:
            config.globalStyle = overrides
        case .segment(let surface):
            config.segmentStyles[surface] = overrides
        case .widget(let id):
            updateWidget(id) { $0.style = overrides }
        }
    }

    /// The style a level starts from before its own changes are applied.
    func inheritedStyle(for scope: StyleScope) -> ResolvedStyle {
        let global = config.globalStyle.applied(to: .macOS)
        switch scope {
        case .global:
            return .macOS
        case .segment:
            return global
        case .widget(let id):
            let surface = widget(id: id)?.surface ?? .desktop
            return config.segmentStyles[surface].applied(to: global)
        }
    }

    func resolvedStyle(for scope: StyleScope) -> ResolvedStyle {
        overrides(for: scope).applied(to: inheritedStyle(for: scope))
    }

    func style(for surface: Surface) -> ResolvedStyle {
        resolvedStyle(for: .segment(surface))
    }

    func style(for widget: WidgetInstance) -> ResolvedStyle {
        widget.style.applied(to: style(for: widget.surface))
    }

    func reset<Value>(_ field: WritableKeyPath<StyleOverrides, Value?>, for scope: StyleScope) {
        var o = overrides(for: scope)
        o[keyPath: field] = nil
        setOverrides(o, for: scope)
    }

    func resetAllStyles() {
        dress(.global, in: StyleOverrides())
    }

    func resetEverything() {
        config = TactConfig.makeDefault()
        select(nil)
        route = .segment(.dock)
    }

    // MARK: Themes

    func apply(_ preset: ThemePreset) {
        dress(.global, in: preset)
    }

    func makeThemeFile(name: String) -> ThemeFile {
        ThemeFile(
            name: name,
            global: config.globalStyle,
            dock: config.segmentStyles.dock,
            desktop: config.segmentStyles.desktop,
            menuBar: config.segmentStyles.menuBar
        )
    }

    func importTheme(_ file: ThemeFile) {
        var c = config
        c.globalStyle = file.global.inBounds
        c.segmentStyles = SegmentStyles(dock: file.dock.inBounds, desktop: file.desktop.inBounds, menuBar: file.menuBar.inBounds)
        config = c
    }

    // MARK: Shelf geometry

    var shelfTileSide: CGFloat {
        config.dock.tileSize > 0 ? CGFloat(config.dock.tileSize) : DockGeometry.matchingTileSide()
    }

    /// Smallest tile that stays readable beside a wide Dock.
    private static let minShelfSide: CGFloat = 36

    /// The shelf's widgets and their geometry. When the shelf is meant to sit
    /// beside the Dock but doesn't fit there, wide tiles become square and all
    /// tiles shrink until it does. If even that is too wide, the normal size is
    /// returned and the shelf moves above the Dock.
    func shelfLayout() -> (widgets: [WidgetInstance], metrics: ShelfMetrics) {
        let widgets = widgets(on: .dock)
        let side = shelfTileSide
        let normal = shelfMetrics(for: widgets, side: side)
        let placement = config.dock.placement
        guard placement == .besideDockRight || placement == .besideDockLeft,
              let screen = NSScreen.screens.first,
              let space = DockGeometry.sideSpace(screen: screen),
              normal.contentSize.width > space
        else { return (widgets, normal) }

        let compact = widgets.map { widget -> WidgetInstance in
            var copy = widget
            copy.size = .small
            return copy
        }
        for candidate in stride(from: side.rounded(.down), through: Self.minShelfSide, by: -1) {
            let metrics = shelfMetrics(for: compact, side: candidate)
            if metrics.contentSize.width <= space { return (compact, metrics) }
        }
        return (widgets, normal)
    }

    private func shelfMetrics(for widgets: [WidgetInstance], side: CGFloat) -> ShelfMetrics {
        let widths = widgets.map { $0.tileWidth(side) }
        return ShelfMetrics(
            side: side,
            spacing: CGFloat(config.dock.spacing),
            padding: max(6, (side * 0.14).rounded()),
            margin: Layout.panelMargin,
            headroom: config.dock.magnify ? (side * 0.12).rounded() : 0,
            widths: widths
        )
    }
}

extension TactConfig {
    /// Visits the looks below "Everything": the three places and every widget in every scene.
    mutating func eachOwnStyle(_ visit: (inout StyleOverrides) -> Void) {
        visit(&segmentStyles.dock)
        visit(&segmentStyles.desktop)
        visit(&segmentStyles.menuBar)
        for s in scenes.indices {
            for w in scenes[s].widgets.indices { visit(&scenes[s].widgets[w].style) }
        }
    }
}
