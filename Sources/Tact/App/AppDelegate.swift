import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: TactModel { TactModel.shared }
    private var editor: EditorWindowController?
    private var desktop: DesktopController?
    private var shelf: ShelfController?
    private var bar: BarController?
    private var cat: CatController?
    private var lockClock: LockClockController?
    private var ambience: AmbienceController?
    private(set) var menuBar: MenuBarController?
    private var dockTile: DockTileController?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build(target: self)
        applyActivationPolicy()

        FontLibrary.shared.registerImportedFonts(fileNames: model.config.importedFonts)
        NowPlayingService.shared.start()
        CalendarService.shared.start()
        BatteryService.shared.start()
        DockAppsService.shared.start()
        WindowGuard.shared.start()
        WindowGuard.shared.startEdgeSnapping()
        FullscreenWatcher.shared.start()
        PowerState.shared.start()
        BadgeService.shared.start()
        // On the first launch, the welcome tour asks for it.
        let welcomes = Welcome.isDue
        if model.config.dock.mode == .bar, model.config.dock.keepWindowsClear, !welcomes {
            WindowGuard.shared.requestPermission()
        }

        // Glass on the desktop and colours taken from the wallpaper need it, with or
        // without this app's window.
        let clock = model.config.lockClock
        if clock.isEnabled {
            if clock.finish == .sculpted, clock.sculptMaterial == .glass { DesktopBackdrop.shared.need(.glass) }
            if clock.depth { DesktopBackdrop.shared.need(.subject) }
        }
        WallpaperProvider.shared.refresh()
        DesktopBackdrop.shared.start()

        desktop = DesktopController(model: model)
        shelf = ShelfController(model: model)
        let bar = BarController(model: model)
        self.bar = bar
        cat = CatController(model: model, bar: bar)
        ambience = AmbienceController(model: model)
        lockClock = LockClockController(model: model)
        menuBar = MenuBarController(model: model, appDelegate: self)
        dockTile = DockTileController(model: model)

        HotKeyCenter.shared.onAction = { [weak self] action in
            self?.perform(action)
        }
        HotKeyCenter.shared.apply(disabled: self.disabledHotKeys(model.config))

        model.$config
            .map(\.general)
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyActivationPolicy()
            }
            .store(in: &cancellables)

        model.$config
            .compactMap { [weak self] config in self?.disabledHotKeys(config) }
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { disabled in HotKeyCenter.shared.apply(disabled: disabled) }
            .store(in: &cancellables)

        // Another app may let go of ⌘0/1/2 later (after you remove them there).
        HotKeyCenter.shared.checkSnapConflicts()
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                HotKeyCenter.shared.checkSnapConflicts()
                guard let self, !HotKeyCenter.shared.taken.isEmpty else { return }
                HotKeyCenter.shared.apply(disabled: self.disabledHotKeys(TactModel.shared.config))
            }
        }

        model.$config
            .map { config -> [WidgetInstance] in
                let scene = config.scenes.first { $0.id == config.activeSceneID }
                return (scene?.widgets ?? []).filter(\.isEnabled)
            }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] widgets in
                let crypto = widgets.filter { $0.kind == .crypto }
                let coins = Set(crypto.flatMap { $0.options.cryptoCoins ?? CryptoService.defaultCoins })
                CryptoService.shared.configure(coins: coins, currency: crypto.first?.options.currency ?? CryptoService.defaultCurrency)
                ClaudeUsageService.shared.setActive(widgets.contains { $0.kind == .claudeUsage })
                WeatherService.shared.configure(city: widgets.first { $0.kind == .weather }.map { $0.options.weatherCity ?? "" })
                ClipboardService.shared.setActive(widgets.contains { $0.kind == .clipboard })
                SystemStatsService.shared.setActive(widgets.contains { $0.kind == .system })
                VolumeService.shared.setActive(widgets.contains { $0.kind == .volume || $0.kind == .turntable })
                LyricsService.shared.setActive(widgets.contains { $0.kind == .lyrics })
                self?.updateSpectrum()
            }
            .store(in: &cancellables)
        // Volumes you gave single apps apply from launch, with or without the widget.
        AppVolumeService.shared.start()

        NowPlayingService.shared.$info
            .map { $0?.isPlaying == true }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateSpectrum() }
            .store(in: &cancellables)
        PowerState.shared.$reduced
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateSpectrum() }
            .store(in: &cancellables)

        Welcome.shared.openStudio = { [weak self] in self?.showEditor(nil) }
        if welcomes {
            Welcome.shared.show()
        } else if model.config.general.openEditorAtLaunch {
            showEditor(nil)
        }
        DebugSnapshot.runIfRequested()
        DemoDirector.shared.startIfRequested()
    }

    func applicationWillTerminate(_ notification: Notification) {
        bar?.prepareForQuit()
        // The adapter is a process of its own: without this it would outlive Tact.
        NowPlayingService.shared.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showEditor(nil) }
        return true
    }

    /// What macOS keeps to reopen windows may then only hold what is expected there.
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        if let info = NowPlayingService.shared.info {
            let title = NSMenuItem(title: Fmt.truncate(info.title, to: 36), action: nil, keyEquivalent: "")
            title.isEnabled = false
            menu.addItem(title)
            if !info.artist.isEmpty {
                let artist = NSMenuItem(title: Fmt.truncate(info.artist, to: 36), action: nil, keyEquivalent: "")
                artist.isEnabled = false
                menu.addItem(artist)
            }
            menu.addItem(.separator())
            menu.addItem(withTitle: info.isPlaying ? "Pause" : "Play", action: #selector(togglePlayback(_:)), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Next", action: #selector(nextTrack(_:)), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Previous", action: #selector(previousTrack(_:)), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        let scenes = NSMenuItem(title: "Scene", action: nil, keyEquivalent: "")
        let sceneMenu = NSMenu()
        for scene in model.config.scenes {
            let item = NSMenuItem(title: scene.name, action: #selector(selectScene(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = scene.id
            item.state = scene.id == model.config.activeSceneID ? .on : .off
            sceneMenu.addItem(item)
        }
        scenes.submenu = sceneMenu
        menu.addItem(scenes)
        menu.addItem(withTitle: model.isHidden ? "Show Tact Surfaces" : "Hide Tact Surfaces", action: #selector(toggleHidden(_:)), keyEquivalent: "").target = self
        return menu
    }

    // MARK: Actions

    @objc func showEditor(_ sender: Any?) {
        openings += 1
        if editor == nil {
            let made = EditorWindowController(model: model)
            editor = made
            closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: made.window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.letGoOfEditor() }
            }
        }
        WallpaperProvider.shared.refresh()
        DesktopBackdrop.shared.start()
        editor?.showWindow(nil)
        editor?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private var closing: NSObjectProtocol?
    /// Counts openings, so a window that came back in time stays.
    private var openings = 0

    /// A closed window still holds all of its pages and previews. It is kept for a moment, in
    /// case it was closed by mistake; after that the next opening builds a new one.
    private func letGoOfEditor() {
        let opening = openings
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, opening == self.openings, let window = self.editor?.window else { return }
            if let closing = self.closing { NotificationCenter.default.removeObserver(closing) }
            self.closing = nil
            window.contentViewController = nil
            self.editor = nil
        }
    }

    /// ⌘H: fades Tact's window out, then hides the app. Dock, widgets and cards stay.
    @objc func hideTact(_ sender: Any?) {
        let windows = NSApp.windows.filter { $0.isVisible && !($0 is TactPanel) }
        guard !windows.isEmpty else {
            NSApp.hide(nil)
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            windows.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: {
            MainActor.assumeIsolated {
                NSApp.hide(nil)
                windows.forEach { $0.alphaValue = 1 }
            }
        })
    }

    func applicationWillUnhide(_ notification: Notification) {
        for window in NSApp.windows where !(window is TactPanel) {
            window.alphaValue = 0
        }
    }

    func applicationDidUnhide(_ notification: Notification) {
        let windows = NSApp.windows.filter { !($0 is TactPanel) }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            windows.forEach { $0.animator().alphaValue = 1 }
        }
    }

    @objc func togglePlayback(_ sender: Any?) {
        NowPlayingService.shared.togglePlayPause()
    }

    @objc func nextTrack(_ sender: Any?) {
        NowPlayingService.shared.next()
    }

    @objc func previousTrack(_ sender: Any?) {
        NowPlayingService.shared.previous()
    }

    @objc func selectScene(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        model.activateScene(id)
    }

    @objc func toggleHidden(_ sender: Any?) {
        model.isHidden.toggle()
        Haptics.play(model.config.general.hapticSurface)
    }

    private func perform(_ action: HotKeyAction) {
        switch action {
        case .toggleVisibility:
            toggleHidden(nil)
        case .openEditor:
            showEditor(nil)
        case .nextScene:
            model.activateNextScene()
        case .playPause:
            NowPlayingService.shared.togglePlayPause()
        case .snapFull, .snapLeft, .snapRight, .snapTopLeft, .snapBottomLeft, .snapTopRight, .snapBottomRight:
            if let placement = action.placement { WindowGuard.shared.snapFrontWindow(placement) }
        }
    }

    /// The equalizer listens only while one is shown and music plays.
    private func updateSpectrum() {
        let config = model.config
        let scene = config.scenes.first { $0.id == config.activeSceneID }
        let wantsLive = (scene?.widgets ?? []).contains { $0.isEnabled && $0.kind == .equalizer && ($0.options.eqLive ?? true) }
        let playing = NowPlayingService.shared.info?.isPlaying == true
        SpectrumService.shared.setActive(wantsLive && playing && !PowerState.shared.reduced)
    }

    /// Turned-off shortcuts, plus the window shortcuts unless the Tact Dock uses them.
    private func disabledHotKeys(_ config: TactConfig) -> Set<String> {
        var disabled = Set(config.general.disabledHotKeys)
        let snapping = config.dock.mode == .bar && config.dock.isEnabled && config.dock.snapShortcuts
        if !snapping {
            disabled.formUnion(HotKeyAction.allCases.filter(\.isSnap).map(\.rawValue))
        }
        return disabled
    }

    private func applyActivationPolicy() {
        let policy: NSApplication.ActivationPolicy = model.config.general.showsInDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
    }
}
