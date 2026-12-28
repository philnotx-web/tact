import AppKit
import SwiftUI
import Combine

/// The Tact icon in the menu bar plus one status item per menu bar widget.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let model: TactModel
    private weak var appDelegate: AppDelegate?
    private var tactItem: NSStatusItem?
    private var items: [UUID: NSStatusItem] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var timer: Timer?
    private var syncScheduled = false

    init(model: TactModel, appDelegate: AppDelegate) {
        self.model = model
        self.appDelegate = appDelegate
        super.init()

        model.$config
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        model.$isHidden
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        let refreshers: [ObservableObjectPublisher] = [
            NowPlayingService.shared.objectWillChange,
            LyricsService.shared.objectWillChange,
            CalendarService.shared.objectWillChange,
            BatteryService.shared.objectWillChange,
            FocusTimerService.shared.objectWillChange
        ]
        Publishers.MergeMany(refreshers)
            .debounce(for: .milliseconds(80), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshTitles() }
            .store(in: &cancellables)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTitles() }
        }
        scheduleSync()
    }

    private func scheduleSync() {
        guard !syncScheduled else { return }
        syncScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.syncScheduled = false
                self?.sync()
            }
        }
    }

    private func sync() {
        if model.config.menuBar.showsTactIcon {
            if tactItem == nil { tactItem = makeTactItem() }
        } else if let item = tactItem {
            NSStatusBar.system.removeStatusItem(item)
            tactItem = nil
        }

        let visible = model.config.menuBar.isEnabled && !model.isHidden
        let widgets = visible ? model.widgets(on: .menuBar) : []
        let ids = Set(widgets.map(\.id))
        for (id, item) in items where !ids.contains(id) {
            NSStatusBar.system.removeStatusItem(item)
            items[id] = nil
        }
        // Create in reverse so the first widget ends up leftmost.
        for widget in widgets.reversed() where items[widget.id] == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let button = item.button {
                button.target = self
                button.action = #selector(itemClicked(_:))
                button.identifier = NSUserInterfaceItemIdentifier(widget.id.uuidString)
                button.imagePosition = .imageLeading
            }
            items[widget.id] = item
        }
        refreshTitles()
    }

    private func refreshTitles() {
        let settings = model.config.menuBar
        let style = model.style(for: .menuBar)
        for (id, item) in items {
            guard let widget = model.widget(id: id), let button = item.button else { continue }
            let text = CompactText.text(for: widget, maxLength: settings.maxLength)
            if settings.showsIcons || text.isEmpty {
                let image = symbolImage(CompactText.symbol(for: widget), title: widget.kind.title)
                if button.image !== image { button.image = image }
            } else if button.image != nil {
                button.image = nil
            }
            let position: NSControl.ImagePosition = text.isEmpty ? .imageOnly : .imageLeading
            if button.imagePosition != position { button.imagePosition = position }
            let title = text.isEmpty ? "" : (button.image == nil ? text : " " + text)
            if settings.useStyleFont {
                let font = style.typeface.nsFont(size: 13 * CGFloat(style.textScale), weight: .regular)
                let attributed = NSAttributedString(string: title, attributes: [.font: font])
                if button.attributedTitle != attributed { button.attributedTitle = attributed }
            } else if button.title != title {
                button.title = title
            }
        }
    }

    /// The menu bar draws an item anew for every picture it is given, also for the same one:
    /// each symbol is made once and only set when it changes.
    private var symbols: [String: NSImage] = [:]

    private func symbolImage(_ symbol: String, title: String) -> NSImage? {
        let key = "\(symbol)|\(title)"
        if let known = symbols[key] { return known }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .medium))
        image?.isTemplate = true
        symbols[key] = image
        return image
    }

    // MARK: Tact item

    private func makeTactItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = TactGlyph.image()
        item.button?.toolTip = "Tact"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let open = NSMenuItem(title: "Open Tact…", action: #selector(openEditor), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())

        let header = NSMenuItem(title: "Scene", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for scene in model.config.scenes {
            let item = NSMenuItem(title: scene.name, action: #selector(selectScene(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = scene.id
            item.state = scene.id == model.config.activeSceneID ? .on : .off
            item.image = NSImage(systemSymbolName: scene.symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        menu.addItem(.separator())

        if !model.config.dock.presets.isEmpty {
            let dockHeader = NSMenuItem(title: "Dock", action: nil, keyEquivalent: "")
            dockHeader.isEnabled = false
            menu.addItem(dockHeader)
            for preset in model.config.dock.presets {
                let item = NSMenuItem(title: preset.name, action: #selector(selectDockPreset(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = preset.id
                item.state = preset.id == model.config.dock.activePresetID ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        if !model.savedLooks.isEmpty {
            let lookHeader = NSMenuItem(title: "Looks", action: nil, keyEquivalent: "")
            lookHeader.isEnabled = false
            menu.addItem(lookHeader)
            for look in model.savedLooks {
                let item = NSMenuItem(title: look.name, action: #selector(selectLook(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = look.id
                item.state = model.scope(look.origin.map { .segment($0) } ?? .global, matches: look) ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        if let info = NowPlayingService.shared.info {
            let now = NSMenuItem(title: Fmt.truncate("\(info.title) – \(info.artist)", to: 40), action: nil, keyEquivalent: "")
            now.isEnabled = false
            menu.addItem(now)
            let toggle = NSMenuItem(title: info.isPlaying ? "Pause" : "Play", action: #selector(togglePlayback), keyEquivalent: "")
            toggle.target = self
            menu.addItem(toggle)
            let next = NSMenuItem(title: "Next", action: #selector(nextTrack), keyEquivalent: "")
            next.target = self
            menu.addItem(next)
            menu.addItem(.separator())
        }

        let hide = NSMenuItem(
            title: model.isHidden ? "Show Tact Surfaces" : "Hide Tact Surfaces",
            action: #selector(toggleHidden),
            keyEquivalent: ""
        )
        hide.target = self
        menu.addItem(hide)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Tact", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func selectLook(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        model.applyLook(id)
    }

    @objc private func selectDockPreset(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        model.applyDockPreset(id)
    }

    @objc private func openEditor() {
        appDelegate?.showEditor(nil)
    }

    @objc private func selectScene(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        model.activateScene(id)
    }

    @objc private func toggleHidden() {
        model.isHidden.toggle()
        Haptics.play(model.config.general.hapticSurface)
    }

    @objc private func togglePlayback() {
        NowPlayingService.shared.togglePlayPause()
    }

    @objc private func nextTrack() {
        NowPlayingService.shared.next()
    }

    /// Where the items are, for recordings (`DemoDirector`): the widgets by kind, and "tact".
    func demoItems() -> [(name: String, frame: NSRect, screen: NSRect)] {
        func place(_ name: String, _ item: NSStatusItem?) -> (name: String, frame: NSRect, screen: NSRect)? {
            guard let window = item?.button?.window, let screen = window.screen ?? NSScreen.screens.first else { return nil }
            return (name, window.frame, screen.frame)
        }
        let widgets = model.widgets(on: .menuBar).compactMap { place($0.kind.rawValue, items[$0.id]) }
        return widgets + [place("tact", tactItem)].compactMap { $0 }
    }

    // MARK: Widget items

    @objc private func itemClicked(_ sender: NSStatusBarButton) {
        guard let raw = sender.identifier?.rawValue,
              let id = UUID(uuidString: raw),
              let window = sender.window else { return }
        CardPresenter.shared.toggle(key: "menubar-\(id)", anchor: window.frame, edge: .below, anchorWindow: window) {
            AnyView(CardContent(widgetID: id).withTactEnvironment())
        }
    }
}
