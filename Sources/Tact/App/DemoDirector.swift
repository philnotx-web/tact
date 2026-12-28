import AppKit
import ImageIO
import SwiftUI

/// Development aid for recording real videos of Tact (see Tools/TactCapture).
///
/// Only active when Tact is launched with TACT_DEMO=1. The recorder sends commands
/// as distributed notifications and Tact answers the same way:
///
///   ping → pong
///   place:<displayID> → placed       move the Dock (and later the Studio) to that display
///   prepare:<scene> → prepared:<scene>
///   play:<scene> → done:<scene>
///   unplace → unplaced               everything back as it was
///
/// The scenes use the real app: real pointer moves and clicks (Tact already has
/// Accessibility access), the real Dock, cards, menus and Studio window.
@MainActor
final class DemoDirector: NSObject {
    static let shared = DemoDirector()
    static let commandName = "app.tact.demo.command"
    static let stateName = "app.tact.demo.state"

    enum Scene: String, CaseIterable {
        case intro, appear, themes, widgets, rearrange, menu, quit, studio, wallpaper, snap
        // For the website, best recorded on the main screen (--main): the desktop
        // widgets, the clock and the ambience live there.
        case tour, cards, clock, ambience, desktop, deskhover, volume
        // On the tidy stage (`DemoStage`), each with a wallpaper of its own.
        case hero, run, looks, motion, sorting, volumes, desk, clocks
        // Your own Dock and desktop as you set them up, but with the stage's songs and
        // numbers: on your wallpaper, and on one of ours.
        case layout, layoutsea
        // The same, one scene for each part of the website.
        case start, owncards, ownvolume, ownlooks, ownambience, ownstudio, menubar
    }

    weak var bar: BarController?
    private(set) var isActive = false

    /// What every scene starts from.
    private var sessionConfig: TactConfig?
    private var userConfig: TactConfig?
    private var frontAppBefore: NSRunningApplication?
    private var studioFrameBefore: NSRect?
    private var studioWasVisible = false
    private var busy = false

    // MARK: Commands

    func startIfRequested() {
        guard ProcessInfo.processInfo.environment["TACT_DEMO"] == "1" else { return }
        isActive = true
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(received(_:)),
            name: Notification.Name(Self.commandName),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSLog("Tact demo mode is on")
    }

    @objc private func received(_ note: Notification) {
        let command = note.object as? String ?? ""
        MainActor.assumeIsolated { handle(command) }
    }

    /// The recording display went away without "unplace" (recorder stopped): clean up.
    @objc private func screensChanged() {
        MainActor.assumeIsolated {
            guard let id = BarScreen.demoDisplayID, Self.screen(for: id) == nil else { return }
            unplace(reply: false)
        }
    }

    private func reply(_ text: String) {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(Self.stateName), object: text, userInfo: nil, deliverImmediately: true
        )
    }

    private func handle(_ command: String) {
        let parts = command.split(separator: ":", maxSplits: 1).map(String.init)
        let verb = parts.first ?? ""
        let argument = parts.count > 1 ? parts[1] : ""
        switch verb {
        case "ping":
            reply("pong")
        case "place":
            guard let id = UInt32(argument) else { return reply("error:bad display") }
            Task { await place(on: id) }
        case "unplace":
            unplace(reply: true)
        case "prepare":
            guard let scene = Scene(rawValue: argument) else { return reply("error:unknown scene \(argument)") }
            Task { await prepare(scene) }
        case "play":
            guard let scene = Scene(rawValue: argument) else { return reply("error:unknown scene \(argument)") }
            guard !busy else { return reply("error:busy") }
            busy = true
            Task {
                if let screen = demoScreen ?? NSScreen.screens.first { DemoLog.shared.begin(on: screen) }
                DemoLog.shared.mark("start")
                await play(scene)
                DemoLog.shared.mark("end")
                DemoLog.shared.end(scene.rawValue)
                busy = false
                reply("done:\(scene.rawValue)")
            }
        default:
            reply("error:unknown command \(command)")
        }
    }

    // MARK: Placement

    static func screen(for id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { $0.displayID == id }
    }

    private var demoScreen: NSScreen? {
        BarScreen.demoDisplayID.flatMap(Self.screen(for:))
    }

    private func place(on id: CGDirectDisplayID) async {
        // A freshly made display takes a moment to show up.
        var screen = Self.screen(for: id)
        for _ in 0..<50 where screen == nil {
            await sleep(0.1)
            screen = Self.screen(for: id)
        }
        guard let screen else { return reply("error:display \(id) not found") }

        if sessionConfig == nil {
            sessionConfig = DemoStage.config()
            userConfig = TactModel.shared.config
            TactModel.shared.config = DemoStage.config()
            frontAppBefore = NSWorkspace.shared.frontmostApplication
            backUpConfigFile()
        }
        setWallpaper("pearl", on: screen)
        BarScreen.demoDisplayID = id
        bar?.demoRefresh()
        // Desktop widgets, clock and ambience follow the Dock to the recording display.
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        await sleep(1.2)
        reply("placed")
    }

    private func unplace(reply shouldReply: Bool) {
        resetScene()
        let stage = demoScreen
        BarScreen.demoDisplayID = nil
        if let userConfig { TactModel.shared.config = userConfig }
        userConfig = nil
        sessionConfig = nil
        bar?.demoRefresh()
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        if let volumeBefore {
            VolumeService.shared.set(volumeBefore)
            self.volumeBefore = nil
        }
        if let main = NSScreen.screens.first, stage?.frame.contains(NSEvent.mouseLocation) != false {
            DemoPointer.warp(to: NSPoint(x: main.frame.midX, y: main.frame.midY))
        }
        frontAppBefore?.activate()
        frontAppBefore = nil
        if shouldReply { reply("unplaced") }
    }

    /// In case Tact stops in the middle of a recording, the settings from before are kept.
    private func backUpConfigFile() {
        let model = TactModel.shared
        let backup = model.supportDirectory.appendingPathComponent("config.before-demo.json")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: model.storageURL, to: backup)
    }

    // MARK: Scenes

    /// Puts things back between scenes, so each starts from the same state.
    private func resetScene() {
        if let sessionConfig, TactModel.shared.config != sessionConfig {
            TactModel.shared.config = sessionConfig
        }
        DockAppsService.shared.demoReset()
        bar?.demoSetHidden(false, animated: false)
        CardPresenter.shared.close(animated: false)
        if let window = studioWindow, let frame = studioFrameBefore {
            window.setFrame(frame, display: true)
            if studioWasVisible { window.orderFront(nil) } else { window.orderOut(nil) }
            studioFrameBefore = nil
        }
        StudioState.shared.page = .dock
        if let lookScopeBefore {
            StudioState.shared.lookScope = lookScopeBefore
            self.lookScopeBefore = nil
        }
    }

    private var lookScopeBefore: StyleScope?
    private var wallpaperChanged = false

    private func copyMainWallpaper(to screen: NSScreen) {
        guard let main = NSScreen.screens.first, let url = NSWorkspace.shared.desktopImageURL(for: main) else { return }
        let options = NSWorkspace.shared.desktopImageOptions(for: main) ?? [:]
        try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
        refreshWallpaper()
    }

    /// Themes go on the Dock itself, like choosing "Dock" on the Look page: a Dock
    /// with a look of its own would hide a theme applied to everything.
    private func applyDockTheme(_ preset: ThemePreset) {
        TactModel.shared.setOverrides(preset.overrides, for: .segment(.dock))
    }

    private func prepare(_ scene: Scene) async {
        resetScene()
        guard let screen = demoScreen ?? NSScreen.screens.first else { return reply("error:no screen") }
        // The pointer waits above the Dock, out of the way. The ambience needs no pointer.
        if scene != .ambience { DemoPointer.warp(to: restPoint(on: screen)) }
        let model = TactModel.shared
        switch scene {
        case .intro:
            if !model.config.dock.magnify { model.config.dock.magnify = true }
            await sleep(0.3)
            bar?.demoSetHidden(true, animated: false)
        case .widgets, .menu, .rearrange, .quit:
            if !model.config.dock.magnify { model.config.dock.magnify = true }
        case .wallpaper:
            applyDockTheme(.macOS)
        case .themes:
            applyDockTheme(.macOS)
        case .appear:
            break
        case .studio:
            lookScopeBefore = StudioState.shared.lookScope
            StudioState.shared.lookScope = .segment(.dock)
            showStudio(on: screen, size: NSSize(width: 1180, height: 820))
        case .snap:
            showStudio(on: screen, size: NSSize(width: 1040, height: 700))
        case .tour, .cards:
            if !model.config.dock.magnify { model.config.dock.magnify = true }
            if !model.widgets(on: .dock).contains(where: { $0.kind == .crypto }) {
                let after = model.widgets(on: .dock).last { $0.kind == .claudeUsage }
                let position = model.widgets(on: .dock).count
                _ = model.insertDockWidget(.crypto, after: after?.dockAnchor, at: position)
            }
            hideStudio()
        case .clock:
            if !model.config.lockClock.isEnabled { model.config.lockClock.isEnabled = true }
            model.config.lockClock.texture = .none
            hideStudio()
        case .ambience:
            model.config.ambience.isEnabled = true
            model.config.ambience.amount = max(model.config.ambience.amount, 0.65)
            model.config.ambience.visibility = max(model.config.ambience.visibility, 0.8)
            hideStudio()
        case .desktop, .deskhover:
            hideStudio()
        case .volume:
            if volumeBefore == nil { volumeBefore = VolumeService.shared.volume }
            hideStudio()
        case .hero:
            dress(.pearl, wall: "pearl", on: screen)
            clock("Pearl", size: 340)
            DemoStage.play(3)
            hideStudio()
            bar?.demoSetHidden(true, animated: false)
        case .run, .sorting:
            dress(.macOS, wall: "ember", on: screen)
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = false
            DemoStage.play(1)
            hideStudio()
        case .looks:
            dress(.macOS, wall: "ember", on: screen)
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = false
            hideStudio()
        case .motion:
            dress(.pearl, wall: "pearl", on: screen)
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = false
            DemoStage.play(3)
            hideStudio()
        case .volumes:
            if volumeBefore == nil { volumeBefore = VolumeService.shared.volume }
            dress(.abalone, wall: "night", on: screen)
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = false
            hideStudio()
        case .desk:
            dress(.abalone, wall: "night", on: screen)
            clock("Chrome", size: 330)
            DemoStage.play(0)
            hideStudio()
        case .clocks:
            dress(.vitrine, wall: "tide", on: screen)
            clock("Pearl", size: 520)
            model.config.desktop.isEnabled = false
            hideStudio()
        case .layout, .layoutsea:
            if let userConfig { model.config = DemoStage.own(userConfig) }
            DockAppsService.shared.demoReset()
            if scene == .layout { copyMainWallpaper(to: screen) } else { setWallpaper("tide", on: screen) }
            DemoStage.play(2)
            hideStudio()
        case .start, .owncards, .ownvolume, .ownlooks, .ownambience, .ownstudio, .menubar:
            if let userConfig { model.config = DemoStage.own(userConfig) }
            DockAppsService.shared.demoReset()
            // Snow and embers want a dark wallpaper; everything else is on your own.
            if scene == .ownambience { setWallpaper("night", on: screen) } else { copyMainWallpaper(to: screen) }
            DemoStage.play(2)
            switch scene {
            case .ownvolume:
                if volumeBefore == nil { volumeBefore = VolumeService.shared.volume }
            case .ownambience:
                model.config.ambience.isEnabled = true
                model.config.ambience.amount = 0.9
                model.config.ambience.visibility = 1
                model.config.ambience.tint = .white
            case .ownstudio, .menubar:
                model.config.menuBar.isEnabled = true
                // Every item once, also the ones switched off at the moment.
                if scene == .menubar {
                    for s in model.config.scenes.indices {
                        for w in model.config.scenes[s].widgets.indices where model.config.scenes[s].widgets[w].surface == .menuBar {
                            model.config.scenes[s].widgets[w].isEnabled = true
                        }
                    }
                }
            default: break
            }
            if scene == .ownstudio {
                lookScopeBefore = StudioState.shared.lookScope
                StudioState.shared.lookScope = .segment(.dock)
                showStudio(on: screen, size: NSSize(width: 1180, height: 820))
            } else {
                hideStudio()
            }
        }
        // The scenes from before, on the stage too.
        switch scene {
        case .appear:
            dress(.vitrine, wall: "tide", on: screen)
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = false
            DemoStage.play(2)
            hideStudio()
        case .cards:
            dress(.vitrine, wall: "tide", on: screen)
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = false
            DemoStage.play(2)
        case .quit:
            dress(.macOS, wall: "ember", on: screen)
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = false
            model.config.dock.barShowsRunningApps = true
            hideStudio()
        case .studio, .snap:
            dress(.abalone, wall: "night", on: screen)
            model.config.general.appearance = .dark
            model.config.lockClock.isEnabled = false
            model.config.desktop.isEnabled = scene == .studio
        case .ambience:
            dress(.abalone, wall: "night", on: screen)
            clock("Chrome", size: 420)
            model.config.desktop.isEnabled = false
            model.config.ambience.isEnabled = true
            model.config.ambience.amount = 0.9
            model.config.ambience.visibility = 1
            model.config.ambience.tint = .white
        default: break
        }
        await sleep(2.2) // wallpaper, icons and models settle
        reply("prepared:\(scene.rawValue)")
    }

    private func play(_ scene: Scene) async {
        switch scene {
        case .intro: await playIntro()
        case .appear: await playAppear()
        case .themes: await playThemes()
        case .widgets: await playWidgets()
        case .rearrange: await playRearrange()
        case .quit: await playQuit()
        case .wallpaper: await playWallpaper()
        case .menu: await playMenu()
        case .studio: await playStudio()
        case .snap: await playSnap()
        case .tour: await playTour()
        case .cards: await playCards()
        case .clock: await playClock()
        case .ambience: await playAmbience()
        case .desktop: await sleep(9)
        case .deskhover: await playDeskHover()
        case .volume: await playVolume()
        case .hero: await playHero()
        case .run: await playRun()
        case .looks: await playLooks()
        case .motion: await playMotion()
        case .sorting: await playSorting()
        case .volumes: await playVolumes()
        case .desk: await playDesk()
        case .clocks: await playClocks()
        case .layout, .layoutsea: await playLayout()
        case .start: await playStart()
        case .owncards: await playCards([.nowPlaying, .volume, .claudeUsage, .lyrics])
        case .ownvolume: await playVolumes([.fader, .led, .wave, .vu, .slider])
        case .ownlooks: await playOwnLooks()
        case .ownambience: await playAmbience()
        case .ownstudio: await playOwnStudio()
        case .menubar: await playMenuBar()
        }
    }

    // MARK: Scenes on the stage

    private func setWallpaper(_ name: String, on screen: NSScreen) {
        try? NSWorkspace.shared.setDesktopImageURL(DemoStage.wallpaper(name), for: screen, options: [:])
        refreshWallpaper()
    }

    /// The new picture is known to macOS a moment later.
    private func refreshWallpaper() {
        Task {
            await sleep(0.7)
            WallpaperProvider.shared.refresh()
        }
    }

    /// Dock and desktop widgets in one theme, on one wallpaper.
    private func dress(_ theme: ThemePreset, wall: String, on screen: NSScreen) {
        setWallpaper(wall, on: screen)
        TactModel.shared.setOverrides(theme.overrides, for: .segment(.dock))
        TactModel.shared.setOverrides(theme.overrides, for: .segment(.desktop))
    }

    private func clock(_ style: String, size: Double) {
        guard let style = ClockStyle.all.first(where: { $0.name == style }) else { return }
        style.apply(&TactModel.shared.config.lockClock)
        TactModel.shared.config.lockClock.size = size
    }

    private func widget(_ kind: WidgetKind) -> (instance: WidgetInstance, item: Item)? {
        guard let w = TactModel.shared.widgets(on: .dock).first(where: { $0.kind == kind }),
              let item = items(prefix: "widget:").first(where: { $0.id == "widget:" + w.id.uuidString }) else { return nil }
        return (w, item)
    }

    /// At one even pace, for long runs along the Dock: only the ends ease.
    private func sweep(to x: CGFloat, y: CGFloat, duration: Double) async {
        await DemoPointer.glide(to: NSPoint(x: x, y: y), duration: duration, even: true)
    }

    /// The opening: the Dock bounces in, the pointer runs along the apps, the song changes.
    private func playHero() async {
        await sleep(0.9)
        DemoLog.shared.mark("dock")
        bar?.demoSetHidden(false, animated: true)
        await sleep(1.7)
        let apps = items(prefix: "app:")
        guard let first = apps.first, let last = apps.last else { return }
        await DemoPointer.glide(to: center(first), duration: 0.9)
        DemoLog.shared.mark("sweep", first.rect.union(last.rect))
        await sweep(to: last.rect.midX, y: last.rect.midY, duration: 3.0)
        if let playing = widget(.nowPlaying) {
            await DemoPointer.glide(to: center(playing.item), duration: 0.7)
            await sleep(0.5)
            DemoLog.shared.mark("song", playing.item.rect)
            DemoStage.play(1)
            await sleep(1.4)
        }
        if let screen = demoScreen { await DemoPointer.glide(to: NSPoint(x: screen.frame.midX, y: screen.frame.midY), duration: 1.1) }
        await sleep(1.4)
    }

    /// There and back along the whole Dock at an even pace.
    private func playRun() async {
        await sleep(0.5)
        let all = items(prefix: "app:") + items(prefix: "widget:")
        guard let first = all.first, let last = all.last else { return }
        await DemoPointer.glide(to: center(first), duration: 0.9)
        DemoLog.shared.mark("sweep")
        await sweep(to: last.rect.midX, y: last.rect.midY, duration: 4.4)
        await sleep(0.3)
        DemoLog.shared.mark("back")
        await sweep(to: first.rect.midX, y: first.rect.midY, duration: 2.6)
        await sleep(0.2)
        if let screen = demoScreen { await DemoPointer.glide(to: restPoint(on: screen), duration: 0.8) }
        await sleep(0.6)
    }

    /// Your own layout: along the Dock, the whole lyrics in their card, then the turntable.
    private func playLayout() async {
        guard let screen = demoScreen ?? NSScreen.screens.first else { return }
        await sleep(2.4)
        let all = (items(prefix: "app:") + items(prefix: "widget:")).sorted { $0.rect.minX < $1.rect.minX }
        guard let first = all.first, let last = all.last else { return }
        await DemoPointer.glide(to: center(first), duration: 0.9)
        DemoLog.shared.mark("sweep", first.rect.union(last.rect))
        await sweep(to: last.rect.midX, y: last.rect.midY, duration: 3.6)
        if let lyrics = widget(.lyrics) {
            await DemoPointer.glide(to: center(lyrics.item), duration: 0.6)
            await sleep(0.4)
            DemoLog.shared.mark("lyrics", lyrics.item.rect)
            await DemoPointer.click()
            await sleep(6.0)
            CardPresenter.shared.close(animated: true)
            DemoLog.shared.mark("close:lyrics")
            await sleep(0.5)
        }
        if let deck = TactModel.shared.widgets(on: .desktop).first(where: { $0.kind == .turntable }), let origin = deck.origin {
            DemoLog.shared.mark("deck")
            await DemoPointer.glide(to: NSPoint(x: screen.frame.minX + origin.x + 172, y: screen.frame.minY + origin.y + 172), duration: 1.0)
            await sleep(1.6)
        }
        await DemoPointer.glide(to: restPoint(on: screen), duration: 1.0)
        await sleep(2.4)
    }

    /// The opening of the website: your desktop, once along the Dock, then a long quiet while.
    private func playStart() async {
        guard let screen = demoScreen ?? NSScreen.screens.first else { return }
        await sleep(1.4)
        let all = (items(prefix: "app:") + items(prefix: "widget:")).sorted { $0.rect.minX < $1.rect.minX }
        if let first = all.first, let last = all.last {
            await DemoPointer.glide(to: center(first), duration: 1.0)
            DemoLog.shared.mark("sweep", first.rect.union(last.rect))
            await sweep(to: last.rect.midX, y: last.rect.midY, duration: 4.6)
            await DemoPointer.glide(to: restPoint(on: screen), duration: 1.1)
        }
        DemoLog.shared.mark("quiet")
        await sleep(12)
    }

    /// Looks with everyday icons on your own Dock and desktop, then one put together by hand:
    /// corners, colour, font, icons. No names, no 3D icons.
    private func playOwnLooks() async {
        let model = TactModel.shared
        let yours = (dock: model.overrides(for: .segment(.dock)), desktop: model.overrides(for: .segment(.desktop)))
        func wear(_ dock: StyleOverrides, _ desktop: StyleOverrides, _ name: String) {
            DemoLog.shared.mark("look:" + name)
            withAnimation(.easeInOut(duration: 0.25)) {
                model.setOverrides(dock, for: .segment(.dock))
                model.setOverrides(desktop, for: .segment(.desktop))
            }
        }
        await sleep(1.6)
        for theme in [ThemePreset.obsidian, .daylight, .ember, .aero, .cyber, .kraft, .nightfall, .lcd, .prism, .keys, .glyph, .graphite] {
            wear(theme.overrides, theme.overrides, theme.id)
            await sleep(1.3)
        }
        wear(yours.dock, yours.desktop, "yours")
        await sleep(1.6)
        var own = StyleOverrides()
        let steps: [(String, (inout StyleOverrides) -> Void)] = [
            ("material", { $0.material = .solid; $0.solidColor = RGBA(hex: 0xEDEBFA); $0.tone = .dark }),
            ("corners", { $0.roundness = 0.35 }),
            ("colour", { $0.solidColor = RGBA(hex: 0x2B2A55); $0.tone = .light; $0.spotColor = RGBA(hex: 0xA9B8FF) }),
            ("font", { $0.typeface = .serif }),
            ("icons", { $0.iconStyle = .line }),
            ("round", { $0.roundness = 1.3; $0.borderOpacity = 0.35 })
        ]
        for (name, change) in steps {
            change(&own)
            wear(own, own, "own-" + name)
            await sleep(1.2)
        }
        wear(yours.dock, yours.desktop, "yours")
        await sleep(1.6)
    }

    /// The Studio on your own setup, without the pages for pets, models and the clock.
    private func playOwnStudio() async {
        let model = TactModel.shared
        await sleep(1.4)
        for page in [StudioPage.desktop, .menuBar, .ambience, .look, .wallpaper, .dock] {
            DemoLog.shared.mark("page:\(page)", studioWindow?.frame)
            withAnimation(.easeInOut(duration: 0.25)) { StudioState.shared.page = page }
            await sleep(1.8)
            if page == .look {
                let yours = model.overrides(for: .segment(.dock))
                for theme in [ThemePreset.obsidian, .daylight, .ember] {
                    DemoLog.shared.mark("theme:" + theme.id)
                    withAnimation(.easeInOut(duration: 0.35)) { applyDockTheme(theme) }
                    await sleep(1.0)
                }
                withAnimation(.easeInOut(duration: 0.35)) { model.setOverrides(yours, for: .segment(.dock)) }
                await sleep(1.0)
            }
        }
        await sleep(0.8)
    }

    /// Tact's items in the menu bar: next event, song and load; the song opens its card,
    /// the Tact icon its menu. Other apps' items stay out of the cut (`regie.py`).
    private func playMenuBar() async {
        guard let screen = demoScreen ?? NSScreen.screens.first, let bar = (NSApp.delegate as? AppDelegate)?.menuBar else { return }
        /// Every screen shows the same items, counted from its right edge.
        func rect(_ name: String) -> NSRect? {
            guard let item = bar.demoItems().first(where: { $0.name == name }) else { return nil }
            return NSRect(x: screen.frame.maxX - (item.screen.maxX - item.frame.minX), y: screen.frame.maxY - (item.screen.maxY - item.frame.minY),
                          width: item.frame.width, height: item.frame.height)
        }
        func visit(_ name: String, _ duration: Double) async -> Bool {
            guard let r = rect(name) else { return false }
            await DemoPointer.glide(to: NSPoint(x: r.midX, y: r.midY), duration: duration)
            DemoLog.shared.mark("item:" + name, r)
            return true
        }
        // macOS draws the bar pale on a screen nobody has clicked yet: open the menu once before.
        if let r = rect("tact") {
            await DemoPointer.glide(to: NSPoint(x: r.midX, y: r.midY), duration: 0.5)
            await DemoPointer.click()
            await sleep(0.6)
            DemoPointer.key(53) // Escape
            await sleep(0.4)
            await DemoPointer.glide(to: restPoint(on: screen), duration: 0.6)
        }
        for item in bar.demoItems() { DemoLog.shared.mark("place:" + item.name, rect(item.name)) }
        await sleep(1.0)
        if await visit("nextEvent", 1.2) { await sleep(1.2) }
        if await visit("nowPlaying", 0.6) {
            await sleep(0.5)
            await DemoPointer.click()
            DemoLog.shared.mark("card")
            await sleep(3.2)
            CardPresenter.shared.close(animated: true)
            DemoLog.shared.mark("close")
            await sleep(0.8)
            DemoStage.play(0)
            await sleep(1.4)
        }
        if await visit("system", 0.6) { await sleep(1.4) }
        if await visit("tact", 0.6), let r = rect("tact") {
            await sleep(0.4)
            await DemoPointer.click()
            DemoLog.shared.mark("menu")
            await sleep(0.8)
            for step in [70.0, 95, 118, 95] {
                await DemoPointer.glide(to: NSPoint(x: r.minX + 60, y: r.minY - step), duration: 0.45)
                await sleep(0.45)
            }
            await sleep(0.6)
            DemoPointer.key(53) // Escape
            DemoLog.shared.mark("menu-close")
            await sleep(0.6)
        }
        await DemoPointer.glide(to: restPoint(on: screen), duration: 1.0)
        await sleep(1.0)
    }

    /// Every look, grouped by wallpaper so that each sits on one that suits it.
    private func playLooks() async {
        guard let screen = demoScreen ?? NSScreen.screens.first else { return }
        let walls: [(String, [ThemePreset])] = [
            ("ember", [.macOS, .keys, .ember, .kraft]),
            ("pearl", [.pearl, .gallery, .atelier, .daylight]),
            ("tide", [.vitrine, .aero, .shelf, .lcd, .ghost]),
            ("night", [.abalone, .prism, .showroom, .glyph, .cyber, .nightfall, .obsidian])
        ]
        await sleep(0.6)
        for (index, (wall, themes)) in walls.enumerated() {
            if index > 0 {
                setWallpaper(wall, on: screen)
                applyDockTheme(themes[0])
                DemoStage.play(index)
                await sleep(1.8)
            }
            for theme in themes {
                withAnimation(.easeInOut(duration: 0.25)) { applyDockTheme(theme) }
                DemoLog.shared.mark("look:" + theme.id)
                await sleep(1.7)
            }
        }
    }

    /// The icons in 3D: every way they answer the pointer.
    private func playMotion() async {
        let model = TactModel.shared
        await sleep(0.4)
        for (index, motion) in IconMotion.allCases.filter({ $0 != .off }).enumerated() {
            model.config.dock.hoverMotion = motion
            let apps = items(prefix: "app:")
            guard apps.count > 7 else { return }
            let a = apps[1], b = apps[7]
            let from = index % 2 == 0 ? a : b, to = index % 2 == 0 ? b : a
            if index == 0 { await DemoPointer.glide(to: center(from), duration: 0.8) }
            DemoLog.shared.mark("motion:" + motion.rawValue, a.rect.union(b.rect))
            await sweep(to: to.rect.midX, y: to.rect.midY, duration: 2.6)
            await sleep(0.25)
        }
        if let screen = demoScreen { await DemoPointer.glide(to: restPoint(on: screen), duration: 0.8) }
        await sleep(0.4)
    }

    /// An app is moved to a new place, another one is dragged out of the Dock.
    private func playSorting() async {
        await sleep(0.4)
        var apps = items(prefix: "app:")
        guard apps.count > 8 else { return }
        let start = center(apps[2])
        await DemoPointer.glide(to: start, duration: 0.8)
        await sleep(0.2)
        DemoLog.shared.mark("lift", apps[2].rect)
        DemoPointer.press()
        await sleep(0.15)
        await DemoPointer.glide(to: NSPoint(x: apps[6].rect.midX + 6, y: start.y + 14), duration: 1.5, dragging: true)
        await sleep(0.25)
        DemoPointer.release()
        DemoLog.shared.mark("drop")
        await sleep(0.8)
        apps = items(prefix: "app:")
        let out = center(apps[4])
        await DemoPointer.glide(to: out, duration: 0.7)
        await sleep(0.2)
        DemoLog.shared.mark("pull", apps[4].rect)
        DemoPointer.press()
        await sleep(0.15)
        await DemoPointer.glide(to: NSPoint(x: out.x + 60, y: out.y + 330), duration: 1.1, dragging: true)
        await sleep(0.35)
        DemoPointer.release()
        DemoLog.shared.mark("gone")
        await sleep(1.3)
    }

    /// The volume tile in its styles, each dragged once.
    private func playVolumes(_ styles: [VolumeStyle] = [.liquid, .marbles, .fader, .neon, .hifi, .led, .wave, .vu]) async {
        let model = TactModel.shared
        VolumeService.shared.set(0.3)
        await sleep(0.4)
        for style in styles {
            guard let volume = widget(.volume) else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                model.updateWidget(volume.instance.id) { $0.options.volumeStyle = style.rawValue }
            }
            let r = volume.item.rect
            await DemoPointer.glide(to: NSPoint(x: r.minX + r.width * 0.3, y: r.midY), duration: 0.45)
            await sleep(0.35)
            DemoLog.shared.mark("volume:" + style.rawValue, r)
            DemoPointer.press()
            await sleep(0.05)
            await DemoPointer.glide(to: NSPoint(x: r.minX + r.width * 0.92, y: r.midY), duration: 0.85, dragging: true)
            await sleep(0.2)
            await DemoPointer.glide(to: NSPoint(x: r.minX + r.width * 0.3, y: r.midY), duration: 0.75, dragging: true)
            DemoPointer.release()
            VolumeService.shared.set(0.3)
            await sleep(0.35)
        }
        if let screen = demoScreen { await DemoPointer.glide(to: restPoint(on: screen), duration: 0.7) }
        await sleep(0.4)
    }

    /// The models on the desktop, visited one after the other.
    private func playDesk() async {
        guard let screen = demoScreen ?? NSScreen.screens.first else { return }
        // Places on the stage, in points from the top left (`DemoStage.config`).
        func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: screen.frame.minX + x, y: screen.frame.minY + y) }
        await sleep(2.6)
        DemoLog.shared.mark("deck")
        await DemoPointer.glide(to: at(236, 1220), duration: 1.0)
        await sleep(1.6)
        DemoLog.shared.mark("cover")
        await DemoPointer.glide(to: at(140, 938), duration: 0.7)
        await DemoPointer.glide(to: at(330, 950), duration: 1.0)
        DemoStage.play(1)
        await sleep(1.2)
        DemoLog.shared.mark("columns")
        await DemoPointer.glide(to: at(236, 758), duration: 0.7)
        await sleep(1.4)
        DemoLog.shared.mark("clock")
        await DemoPointer.glide(to: at(980, 1160), duration: 1.0)
        await DemoPointer.glide(to: at(1600, 1220), duration: 1.6)
        DemoLog.shared.mark("pets")
        await DemoPointer.glide(to: at(2260, 930), duration: 1.0)
        await sleep(0.3)
        await DemoPointer.click()
        await sleep(1.6)
        await DemoPointer.glide(to: at(2380, 910), duration: 0.6)
        await DemoPointer.click()
        await sleep(1.4)
        DemoLog.shared.mark("orrery")
        await DemoPointer.glide(to: at(2324, 1210), duration: 0.8)
        await sleep(1.8)
        await DemoPointer.glide(to: at(1280, 520), duration: 1.0)
        await sleep(0.8)
    }

    /// The clock: figures with a body, then gradients and textures. The pointer
    /// wanders below it, the figures turn along.
    private func playClocks() async {
        guard let screen = demoScreen ?? NSScreen.screens.first else { return }
        let model = TactModel.shared
        await sleep(0.8)
        var right = true
        for name in ["Pearl", "Chrome", "Balloon", "Jelly", "Crystal", "Glass", "Serif", "Sunset", "Neon"] {
            clock(name, size: 520)
            DemoLog.shared.mark("clock:" + name)
            await DemoPointer.glide(to: NSPoint(x: screen.frame.midX + (right ? 620 : -620), y: screen.frame.minY + 760), duration: 1.6)
            right.toggle()
            await sleep(0.1)
        }
        clock("Bold", size: 520)
        for texture in [ClockTexture.fire, .water, .aurora] {
            model.config.lockClock.texture = texture
            DemoLog.shared.mark("clock:" + texture.rawValue)
            await sleep(2.6)
        }
    }

    /// Slowly along the whole Dock: the apps grow under the pointer, every widget shows its hover state.
    private func playTour() async {
        await sleep(0.8)
        let apps = items(prefix: "app:")
        guard let first = apps.first, let last = apps.last else { return }
        await DemoPointer.glide(to: center(first), duration: 1.1)
        await sleep(0.5)
        await DemoPointer.glide(to: center(last), duration: Double(apps.count) * 0.3)
        await sleep(0.4)
        // Widget positions move while the apps are magnified: ask again for each.
        for id in items(prefix: "widget:").map(\.id) {
            guard let item = items(prefix: "widget:").first(where: { $0.id == id }) else { continue }
            await DemoPointer.glide(to: center(item), duration: 0.55)
            await sleep(1.2)
        }
        if let screen = demoScreen {
            await DemoPointer.glide(to: restPoint(on: screen), duration: 0.9)
        }
        await sleep(0.8)
    }

    /// Claude Limits, Crypto and Now Playing each open their card.
    private func playCards(_ kinds: [WidgetKind] = [.nowPlaying, .volume, .claudeUsage, .crypto]) async {
        await sleep(0.6)
        for kind in kinds {
            guard let widget = TactModel.shared.widgets(on: .dock).first(where: { $0.kind == kind }),
                  let item = items(prefix: "widget:").first(where: { $0.id == "widget:" + widget.id.uuidString }) else { continue }
            // Now Playing by its cover: the buttons beside it would change the music.
            let point = kind == .nowPlaying
                ? NSPoint(x: item.rect.minX + min(item.rect.height * 0.5, item.rect.width * 0.25), y: item.rect.midY)
                : center(item)
            await DemoPointer.glide(to: point, duration: 0.8)
            await sleep(0.4)
            DemoLog.shared.mark("card:" + kind.rawValue, item.rect)
            await DemoPointer.click()
            await sleep(3.4)
            DemoLog.shared.mark("close:" + kind.rawValue)
            CardPresenter.shared.close(animated: true)
            await sleep(0.9)
        }
        if let screen = demoScreen {
            await DemoPointer.glide(to: restPoint(on: screen), duration: 0.8)
        }
        await sleep(0.5)
    }

    /// The clock on the wallpaper: every style, then every texture inside the digits.
    private func playClock() async {
        let model = TactModel.shared
        await sleep(1.0)
        for style in ClockStyle.all {
            withAnimation(.easeInOut(duration: 0.4)) { style.apply(&model.config.lockClock) }
            await sleep(1.4)
        }
        if let sunset = ClockStyle.all.first(where: { $0.name == "Bold" }) { sunset.apply(&model.config.lockClock) }
        for texture in ClockTexture.allCases where texture != .none {
            model.config.lockClock.texture = texture
            await sleep(2.6)
        }
        model.config.lockClock.texture = .none
        await sleep(0.8)
    }

    /// Dust, snow, embers, fireflies, waves and fish over the wallpaper.
    private func playAmbience() async {
        await sleep(1.0)
        for effect in AmbienceEffect.allCases {
            TactModel.shared.config.ambience.effect = effect
            DemoLog.shared.mark("ambience:" + effect.rawValue)
            await sleep(4.2)
        }
    }

    private var volumeBefore: Double?

    /// Drag the volume tile down, up and back to where it was (no sound is played).
    private func playVolume() async {
        guard let widget = TactModel.shared.widgets(on: .dock).first(where: { $0.kind == .volume }),
              let item = items(prefix: "widget:").first(where: { $0.id == "widget:" + widget.id.uuidString }) else { return }
        let start = VolumeService.shared.volume
        let width = item.rect.width
        let y = item.rect.midY
        // Where the current level sits on the tile, so the drag starts at the edge of the fill.
        let x0 = item.rect.minX + width * CGFloat(start)
        await sleep(0.5)
        await DemoPointer.glide(to: NSPoint(x: x0, y: y), duration: 0.7)
        await sleep(0.2)
        DemoPointer.press()
        await sleep(0.1)
        await DemoPointer.glide(to: NSPoint(x: item.rect.minX + width * 0.12, y: y), duration: 0.6, dragging: true)
        await sleep(0.15)
        await DemoPointer.glide(to: NSPoint(x: item.rect.minX + width * 0.95, y: y), duration: 0.8, dragging: true)
        await sleep(0.15)
        await DemoPointer.glide(to: NSPoint(x: x0, y: y), duration: 0.5, dragging: true)
        DemoPointer.release()
        VolumeService.shared.set(start)
        await sleep(0.4)
        if let screen = demoScreen {
            await DemoPointer.glide(to: restPoint(on: screen), duration: 0.7)
        }
        await sleep(0.3)
    }

    /// The pointer visits every widget on the desktop, top to bottom.
    private func playDeskHover() async {
        guard let screen = demoScreen ?? NSScreen.screens.first else { return }
        let panels = NSApp.windows
            .filter { $0 is TactPanel && $0.isVisible && $0.level.rawValue < NSWindow.Level.normal.rawValue && $0.frame.intersects(screen.frame) }
            .filter { $0.frame.width > 60 && $0.frame.height > 60 && $0.frame.width < screen.frame.width * 0.6 }
            .sorted { ($0.frame.maxY, -$0.frame.minX) > ($1.frame.maxY, -$1.frame.minX) }
        await sleep(0.6)
        for panel in panels {
            await DemoPointer.glide(to: NSPoint(x: panel.frame.midX, y: panel.frame.midY), duration: 0.6)
            await sleep(1.0)
        }
        await DemoPointer.glide(to: restPoint(on: screen), duration: 0.8)
        await sleep(0.5)
    }

    /// Out of the way for scenes on the desktop; back afterwards (resetScene).
    private func hideStudio() {
        guard let window = studioWindow, studioFrameBefore == nil else { return }
        studioWasVisible = window.isVisible
        studioFrameBefore = window.frame
        window.orderOut(nil)
    }

    /// The Dock slides in, then the pointer runs along the apps.
    private func playIntro() async {
        await sleep(0.5)
        bar?.demoSetHidden(false, animated: true)
        await sleep(1.4)
        let apps = items(prefix: "app:")
        guard let first = apps.first, let last = apps.last else { return }
        await DemoPointer.glide(to: center(first), duration: 1.0)
        await sleep(0.35)
        await DemoPointer.glide(to: center(last), duration: Double(apps.count) * 0.24)
        await sleep(0.6)
        await DemoPointer.glide(to: NSPoint(x: center(last).x + 40, y: center(last).y + 260), duration: 0.8)
        await sleep(0.6)
    }

    /// Every way the Dock can appear.
    private func playAppear() async {
        let model = TactModel.shared
        await sleep(0.5)
        // Quick, for the website: each one goes out and comes back once.
        for style in [BarAnimation.slide, .bounce, .pop, .float, .fade] {
            model.config.dock.barAnimation = style
            await sleep(0.15)
            DemoLog.shared.mark("out:" + style.rawValue)
            bar?.demoSetHidden(true, animated: true)
            await sleep(0.75)
            DemoLog.shared.mark("in:" + style.rawValue)
            bar?.demoSetHidden(false, animated: true)
            await sleep(1.5)
        }
    }

    private func playThemes() async {
        let presets = ThemePreset.all
        await sleep(0.8)
        // Fast: every look once, ending on macOS again, so the video loops cleanly.
        for preset in presets.dropFirst() {
            withAnimation(.easeInOut(duration: 0.3)) { applyDockTheme(preset) }
            await sleep(0.85)
        }
        withAnimation(.easeInOut(duration: 0.3)) { applyDockTheme(.macOS) }
        await sleep(0.8)
    }

    /// Hover the widgets, open the Now Playing card, drag a widget to a new place.
    private func playWidgets() async {
        let widgets = items(prefix: "widget:")
        guard let first = widgets.first else { return }
        await sleep(0.4)
        await DemoPointer.glide(to: center(first), duration: 1.0)
        for item in widgets.dropFirst() {
            await sleep(0.45)
            await DemoPointer.glide(to: center(item), duration: 0.35)
        }
        await sleep(0.5)

        let instances = TactModel.shared.widgets(on: .dock)
        if let playing = instances.first(where: { $0.kind == .nowPlaying }),
           let item = widgets.first(where: { $0.id == "widget:" + playing.id.uuidString }) {
            // On the cover: under the pointer the widget shows play and skip
            // buttons, and a click there would change the music.
            let cover = NSPoint(x: item.rect.minX + min(item.rect.height * 0.5, item.rect.width * 0.25), y: item.rect.midY)
            await DemoPointer.glide(to: cover, duration: 0.6)
            await sleep(0.25)
            await DemoPointer.click()
            await sleep(2.8)
            await DemoPointer.click()
            await sleep(0.8)
        }

        // Drag a small widget one place to the right and back.
        if let index = instances.indices.first(where: { instances[$0].size != .medium && $0 + 1 < instances.count }),
           let item = widgets.first(where: { $0.id == "widget:" + instances[index].id.uuidString }),
           let next = widgets.first(where: { $0.id == "widget:" + instances[index + 1].id.uuidString }) {
            let start = center(item)
            await DemoPointer.glide(to: start, duration: 0.6)
            await sleep(0.3)
            DemoPointer.press()
            await sleep(0.25)
            let distance = next.rect.maxX - item.rect.maxX
            await DemoPointer.glide(to: NSPoint(x: start.x + distance, y: start.y), duration: 0.9, dragging: true)
            await sleep(0.35)
            DemoPointer.release()
            await sleep(0.9)
            DemoPointer.press()
            await sleep(0.25)
            await DemoPointer.glide(to: start, duration: 0.9, dragging: true)
            await sleep(0.35)
            DemoPointer.release()
            await sleep(0.6)
        }
        await DemoPointer.glide(to: NSPoint(x: first.rect.midX, y: first.rect.maxY + 260), duration: 0.8)
        await sleep(0.4)
    }

    /// Right-click an app: the menu opens above the icon.
    private func playMenu() async {
        let apps = items(prefix: "app:")
        let target = apps.first { $0.id == "app:com.apple.finder" } ?? apps.first
        guard let target else { return }
        await sleep(0.4)
        await DemoPointer.glide(to: center(target), duration: 1.0)
        await sleep(0.5)
        await DemoPointer.click(right: true)
        await sleep(1.0)
        // The menu opens to the right of the icon: up over Finder's places, then close it.
        let point = center(target)
        await DemoPointer.glide(to: NSPoint(x: point.x + 80, y: point.y + 90), duration: 0.6)
        await sleep(0.4)
        await DemoPointer.glide(to: NSPoint(x: point.x + 80, y: point.y + 170), duration: 0.7)
        await sleep(0.3)
        await DemoPointer.glide(to: NSPoint(x: point.x + 80, y: point.y + 125), duration: 0.4)
        await sleep(0.9)
        DemoPointer.key(53) // Escape
        await sleep(0.6)
        await DemoPointer.glide(to: NSPoint(x: point.x, y: point.y + 280), duration: 0.8)
        await sleep(0.4)
    }

    /// The Studio window, page by page; on Look, two themes change the Dock live.
    private func playStudio() async {
        await sleep(0.8)
        // Every page (the clock page is left out while it is being reworked),
        // a short scroll through each, and back to the Dock page where it began.
        let pages: [StudioPage] = [.desktop, .menuBar, .ambience, .gadgets, .look, .wallpaper, .settings, .dock]
        for page in pages {
            DemoLog.shared.mark("page:\(page)", studioWindow?.frame)
            withAnimation(.easeInOut(duration: 0.25)) { StudioState.shared.page = page }
            await sleep(0.9)
            if page == .look {
                for preset in [ThemePreset.prism, .glyph, .vitrine, .abalone] {
                    DemoLog.shared.mark("theme:" + preset.id)
                    withAnimation(.easeInOut(duration: 0.35)) { applyDockTheme(preset) }
                    await sleep(0.8)
                }
            } else if page != .dock, let window = studioWindow {
                DemoPointer.warp(to: NSPoint(x: window.frame.midX + 120, y: window.frame.midY))
                await DemoPointer.scroll(by: -420, duration: 0.7)
                await sleep(0.45)
                await DemoPointer.scroll(by: 420, duration: 0.4)
                await sleep(0.2)
            }
        }
        await sleep(0.6)
    }

    /// Now Playing goes in between the apps, then two widgets are swapped for
    /// others through their menus: quick, one after the other.
    private func playRearrange() async {
        let model = TactModel.shared
        await sleep(0.5)
        if let playing = model.widgets(on: .dock).first(where: { $0.kind == .nowPlaying }),
           let item = items(prefix: "widget:").first(where: { $0.id == "widget:" + playing.id.uuidString }) {
            let apps = items(prefix: "app:")
            if apps.count >= 3 {
                let left = apps[apps.count - 3]
                // Held by its cover: the buttons next to it would take the click.
                let grip = NSPoint(x: item.rect.minX + min(item.rect.height * 0.5, item.rect.width * 0.25), y: item.rect.midY)
                await DemoPointer.glide(to: grip, duration: 0.7)
                await sleep(0.2)
                DemoPointer.press()
                await sleep(0.2)
                let target = NSPoint(x: left.rect.maxX + 8 + (grip.x - item.rect.minX), y: grip.y)
                await DemoPointer.glide(to: target, duration: 1.2, dragging: true)
                await sleep(0.25)
                DemoPointer.release()
                await sleep(0.8)
            }
        }
        await replace(.focusTimer, with: .crypto)
        let second: WidgetKind = model.widgets(on: .dock).contains { $0.kind == .claudeUsage } ? .claudeUsage : .battery
        await replace(second, with: .volume)
        if let screen = demoScreen {
            await DemoPointer.glide(to: restPoint(on: screen), duration: 0.8)
        }
        await sleep(0.4)
    }

    /// Right-click a widget, Replace with, pick another one with the arrow keys.
    private func replace(_ kind: WidgetKind, with new: WidgetKind) async {
        guard let widget = TactModel.shared.widgets(on: .dock).first(where: { $0.kind == kind }),
              let item = items(prefix: "widget:").first(where: { $0.id == "widget:" + widget.id.uuidString }) else { return }
        await DemoPointer.glide(to: center(item), duration: 0.55)
        await sleep(0.2)
        await DemoPointer.click(right: true)
        await sleep(0.4)
        // Down to "Replace with" (Open, Make Wide, Replace with), → opens its list
        // with the first entry marked, then down to the new kind.
        for _ in 0..<3 {
            DemoPointer.key(125)
            await sleep(0.08)
        }
        DemoPointer.key(124)
        await sleep(0.3)
        let choices = WidgetKind.allCases.filter(\.isAddable).sorted { $0.title < $1.title }.filter { $0 != kind }
        for _ in 0..<(choices.firstIndex(of: new) ?? 0) {
            DemoPointer.key(125)
            await sleep(0.05)
        }
        await sleep(0.3)
        DemoPointer.key(36) // Return
        await sleep(1.1)
    }

    /// An app quits and its icon leaves the Dock: dissolving, sinking, fading.
    /// Uses Calculator, opened hidden, and only when it isn't running already,
    /// so none of your own apps is quit.
    private func playQuit() async {
        let bundleID = "com.apple.calculator"
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        let model = TactModel.shared
        for (index, style) in [QuitAnimation.dissolve, .sink, .shrink].enumerated() {
            model.config.dock.quitAnimation = style
            DemoLog.shared.mark("open:" + style.rawValue)
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.hides = true
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            await sleep(1.3)
            guard let item = items(prefix: "app:").first(where: { $0.id == "app:" + bundleID }) else { continue }
            let point = center(item)
            DemoLog.shared.mark("quit:" + style.rawValue, item.rect)
            if index < 0 {
                // Through the real menu: ↑ marks its last entry, Quit.
                await DemoPointer.glide(to: point, duration: 0.8)
                await sleep(0.3)
                await DemoPointer.click(right: true)
                await sleep(0.6)
                DemoPointer.key(126)
                await sleep(0.45)
                DemoPointer.key(36)
            } else {
                await DemoPointer.glide(to: NSPoint(x: point.x, y: point.y + 170), duration: 0.5)
                await sleep(0.4)
                NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.terminate()
            }
            await sleep(1.7)
        }
    }

    /// The wallpaper changes and the Dock takes on its color.
    private func playWallpaper() async {
        guard let screen = demoScreen else { return }
        let folder = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("wallpapers")
        let urls = ["field-ember", "field-tide", "tact-logo", "field-chalk"]
            .map { folder.appendingPathComponent("\($0)-5120x2880.png") }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        await sleep(1.0)
        for url in urls {
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
            wallpaperChanged = true
            await sleep(0.5)
            if let color = Self.averageColor(of: url) {
                withAnimation(.easeInOut(duration: 0.6)) {
                    var o = ThemePreset.macOS.overrides
                    o.tintMode = .color
                    o.tintColor = color
                    o.tintStrength = 0.35
                    o.spotColor = color.shifted(0.35)
                    TactModel.shared.setOverrides(o, for: .segment(.dock))
                }
            }
            await sleep(1.9)
        }
    }

    private static func averageColor(of url: URL) -> RGBA? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 64
              ] as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let pixel = data.bindMemory(to: UInt8.self, capacity: 4)
        return RGBA(Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255)
    }

    /// ⌘1, ⌘2, ⌘0: the window fills the left half, the right half, the whole screen,
    /// always ending above the Dock.
    private func playSnap() async {
        guard let window = studioWindow, let screen = window.screen ?? demoScreen else { return }
        let start = window.frame
        await sleep(0.9)
        for placement in [WindowGuard.Placement.left, .right, .full] {
            DemoLog.shared.mark("snap:\(placement)")
            window.setFrame(WindowGuard.shared.targetRect(placement, on: screen), display: true)
            await sleep(1.4)
        }
        window.setFrame(start, display: true)
        await sleep(1.0)
    }

    // MARK: Helpers

    private struct Item {
        let id: String
        let rect: NSRect
    }

    private func items(prefix: String) -> [Item] {
        (bar?.demoItems() ?? []).filter { $0.id.hasPrefix(prefix) }.map { Item(id: $0.id, rect: $0.rect) }
    }

    private func center(_ item: Item) -> NSPoint {
        NSPoint(x: item.rect.midX, y: item.rect.midY)
    }

    private func restPoint(on screen: NSScreen) -> NSPoint {
        NSPoint(x: screen.frame.midX - 160, y: screen.frame.minY + 380)
    }

    private var studioWindow: NSWindow? {
        NSApp.windows.first { !($0 is TactPanel) && $0.title == "Tact" }
    }

    private func showStudio(on screen: NSScreen, size: NSSize) {
        (NSApp.delegate as? AppDelegate)?.showEditor(nil)
        guard let window = studioWindow else { return }
        // macOS turns them into its purple recording sign.
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        studioWasVisible = window.isVisible
        studioFrameBefore = window.frame
        let area = WindowGuard.shared.usableArea(on: screen)
        let frame = NSRect(
            x: (area.midX - size.width / 2).rounded(),
            y: (area.midY - size.height / 2).rounded(),
            width: size.width,
            height: size.height
        )
        window.setFrame(frame, display: true)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

/// Real pointer input, posted like a mouse would (needs Accessibility access).
@MainActor
enum DemoPointer {
    private static let source = CGEventSource(stateID: .hidSystemState)
    private static var buttonDown = false

    /// Quartz puts the origin at the top left of the main screen, Cocoa at the bottom left.
    private static func quartz(_ point: NSPoint) -> CGPoint {
        CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.height ?? 0) - point.y)
    }

    private static var location: CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    /// Speeds up and slows down over the first and last eighth.
    private static func evenly(_ t: Double) -> Double {
        let e = 0.125, v = 1 / (1 - e)
        if t < e { return v * t * t / (2 * e) }
        if t > 1 - e { return 1 - v * (1 - t) * (1 - t) / (2 * e) }
        return v * (t - e / 2)
    }

    private static func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton = .left) {
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)?
            .post(tap: .cghidEventTap)
    }

    static func warp(to point: NSPoint) {
        let target = quartz(point)
        CGWarpMouseCursorPosition(target)
        CGAssociateMouseAndMouseCursorPosition(1)
        post(.mouseMoved, at: target)
    }

    /// Moves along a slight curve, easing in and out, 120 steps a second.
    /// `even`: one steady pace, only the ends ease.
    static func glide(to point: NSPoint, duration: Double, dragging: Bool = false, even: Bool = false) async {
        let start = location
        let end = quartz(point)
        let dx = end.x - start.x, dy = end.y - start.y
        let length = max(hypot(dx, dy), 1)
        let bend = even ? 0 : min(36, length * 0.08)
        // By the clock, not by counting steps: a late step does not slow the way down.
        let began = CACurrentMediaTime()
        var t = 0.0
        while t < 1 {
            t = min(1, (CACurrentMediaTime() - began) / max(duration, 0.01))
            let eased = even ? evenly(t) : t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
            let lift = sin(t * .pi) * bend
            let p = CGPoint(
                x: start.x + dx * eased + (-dy / length) * lift,
                y: start.y + dy * eased + (dx / length) * lift
            )
            post(dragging ? .leftMouseDragged : .mouseMoved, at: p)
            try? await Task.sleep(nanoseconds: 8_333_333)
        }
    }

    /// Scrolls whatever is under the pointer, smoothly, in pixels (negative: down the page).
    static func scroll(by pixels: Double, duration: Double) async {
        let steps = max(2, Int(duration * 60))
        var done = 0.0
        for step in 1...steps {
            let t = Double(step) / Double(steps)
            let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
            let target = pixels * eased
            let delta = Int32((target - done).rounded())
            done += Double(delta)
            CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: delta, wheel2: 0, wheel3: 0)?
                .post(tap: .cghidEventTap)
            try? await Task.sleep(nanoseconds: 16_666_667)
        }
    }

    static func click(right: Bool = false) async {
        let point = location
        post(right ? .rightMouseDown : .leftMouseDown, at: point, button: right ? .right : .left)
        try? await Task.sleep(nanoseconds: 90_000_000)
        post(right ? .rightMouseUp : .leftMouseUp, at: point, button: right ? .right : .left)
    }

    static func press() {
        buttonDown = true
        post(.leftMouseDown, at: location)
    }

    static func release() {
        buttonDown = false
        post(.leftMouseUp, at: location)
    }

    static func key(_ code: CGKeyCode) {
        CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
