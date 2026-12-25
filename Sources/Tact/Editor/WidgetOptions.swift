import SwiftUI
import AppKit

// MARK: - Widget options

struct WidgetOptionsSection: View {
    let widget: WidgetInstance
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var timer: FocusTimerService

    func option<Value>(_ keyPath: WritableKeyPath<WidgetOptions, Value?>, default fallback: Value) -> Binding<Value> {
        Binding(
            get: { model.widget(id: widget.id)?.options[keyPath: keyPath] ?? fallback },
            set: { value in model.updateWidget(widget.id) { $0.options[keyPath: keyPath] = value } }
        )
    }

    var body: some View {
        Section("Widget") {
            if widget.surface != .menuBar {
                Picker("Size", selection: Binding(
                    get: { widget.size },
                    set: { value in model.updateWidget(widget.id) { $0.size = value } }
                )) {
                    ForEach(WidgetSize.allCases) { size in
                        Text(sizeTitle(size)).tag(size)
                    }
                }
            }
            switch widget.kind {
            case .nowPlaying:
                Picker("Progress", selection: option(\.progressStyle, default: ProgressStyle.bar)) {
                    ForEach(ProgressStyle.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                Toggle("Show app icon", isOn: option(\.showsAppIcon, default: true))
            case .clock:
                Toggle("Show seconds", isOn: option(\.clockSeconds, default: false))
                Picker("Format", selection: Binding<Int>(
                    get: {
                        switch model.widget(id: widget.id)?.options.clock24h {
                        case .some(true): return 24
                        case .some(false): return 12
                        case .none: return 0
                        }
                    },
                    set: { value in
                        model.updateWidget(widget.id) { $0.options.clock24h = value == 0 ? nil : (value == 24) }
                    }
                )) {
                    Text("System").tag(0)
                    Text("12-hour").tag(12)
                    Text("24-hour").tag(24)
                }
            case .focusTimer:
                Stepper(
                    "Session: \(option(\.timerMinutes, default: 25).wrappedValue) min",
                    value: option(\.timerMinutes, default: 25),
                    in: 1...120,
                    step: 5
                )
                .onChange(of: model.widget(id: widget.id)?.options.timerMinutes) { _, newValue in
                    if let minutes = newValue, timer.isIdle { timer.setMinutes(minutes) }
                }
            case .note:
                Button("Clear Note") {
                    model.updateWidget(widget.id) { $0.options.noteText = nil }
                }
            case .crypto:
                CryptoOptions(widget: widget)
            case .equalizer:
                Picker("Style", selection: Binding(
                    get: { EqualizerStyle.from(model.widget(id: widget.id)?.options.eqStyle).rawValue },
                    set: { value in model.updateWidget(widget.id) { $0.options.eqStyle = value } }
                )) {
                    ForEach(EqualizerStyle.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Follow the real sound", isOn: option(\.eqLive, default: true))
            case .lyrics:
                Text("Words and times come from LRCLIB, a free and open collection. Tact sends it the song's title and artist while this widget is on, never what you watch in a browser. Click a line to play from there.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .claudeUsage:
                ClaudeLimitsSettings()
                Button("Refresh Now") { ClaudeUsageService.shared.refreshNow() }
            case .weather:
                TextField("City", text: Binding(
                    get: { model.widget(id: widget.id)?.options.weatherCity ?? "" },
                    set: { value in model.updateWidget(widget.id) { $0.options.weatherCity = value } }
                ))
                .onSubmit { WeatherService.shared.refresh() }
            case .fileShelf:
                Button("Clear Shelf") { model.updateWidget(widget.id) { $0.options.shelfFiles = [] } }
            case .clipboard:
                Button("Clear History") { ClipboardService.shared.clear() }
            case .volume:
                VolumeLookOptions(widget: widget)
                Picker("Controls", selection: Binding(
                    get: { model.widget(id: widget.id)?.options.volumeTarget },
                    set: { value in model.updateWidget(widget.id) { $0.options.volumeTarget = value } }
                )) {
                    ForEach(VolumeTargets.choices(including: widget.options.volumeTarget), id: \.self) { id in
                        Text(VolumeTargets.name(of: id)).tag(id)
                    }
                }
                .onAppear { AppVolumeService.shared.refreshNow() }
                if !AppVolumeService.shared.levels.isEmpty {
                    Button("All Apps to Full Volume") { AppVolumeService.shared.resetAll() }
                }
            case .turntable:
                Picker("Stands on", selection: option(\.deckPlinth, default: "widget")) {
                    Text("Like my widgets").tag("widget")
                    Text("Its own case").tag("noir")
                }
                finishPicker
                Picker("Record", selection: option(\.recordKind, default: RecordKind.black.rawValue)) {
                    ForEach(RecordKind.allCases) { Text($0.title).tag($0.rawValue) }
                }
            case .habitat:
                Picker("Look", selection: option(\.petLook, default: "model")) {
                    Text("3D").tag("model")
                    Text("Pixel").tag("pixel")
                }
                ForEach(PetKind.allCases) { pet in
                    Toggle(pet.title, isOn: Binding(
                        get: { (model.widget(id: widget.id)?.options.pets ?? ["cat", "claude"]).contains(pet.rawValue) },
                        set: { on in
                            model.updateWidget(widget.id) { w in
                                var list = w.options.pets ?? ["cat", "claude"]
                                if on, !list.contains(pet.rawValue), list.count < 4 { list.append(pet.rawValue) }
                                if !on, list.count > 1 { list.removeAll { $0 == pet.rawValue } }
                                w.options.pets = list
                            }
                        }
                    ))
                }
                Text("Up to four. Click a pet to pet it, the ball to kick it, the lawn to call everyone. The cat wears the coat from Studio → Desktop → Pixel Cat.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            case .wallClock:
                Toggle("Figures of glass", isOn: option(\.wallGlass, default: true))
                Toggle("Subject in front (depth)", isOn: option(\.clockDepth, default: true))
                Toggle("Show date", isOn: option(\.clockDate, default: true))
                Text("Depth uses the subject Vision finds in your wallpaper. Not every picture has one.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            case .bigClock:
                finishPicker
                Toggle("Show date", isOn: option(\.clockDate, default: true))
                Picker("Format", selection: Binding<Int>(
                    get: {
                        switch model.widget(id: widget.id)?.options.clock24h {
                        case .some(true): return 24
                        case .some(false): return 12
                        case .none: return 0
                        }
                    },
                    set: { value in
                        model.updateWidget(widget.id) { $0.options.clock24h = value == 0 ? nil : (value == 24) }
                    }
                )) {
                    Text("System").tag(0)
                    Text("12-hour").tag(12)
                    Text("24-hour").tag(24)
                }
            case .sculpture:
                Picker("Shape", selection: option(\.sculptForm, default: SculptForm.drop.rawValue)) {
                    ForEach(SculptForm.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Material", selection: option(\.sculptMaterial, default: SculptMaterial.nacre.rawValue)) {
                    ForEach(SculptMaterial.allCases) { Text($0.title).tag($0.rawValue) }
                }
                ColorPicker("Colour", selection: Binding(
                    get: { (model.widget(id: widget.id)?.options.sculptColor ?? RGBA(hex: 0x161B26)).color },
                    set: { value in model.updateWidget(widget.id) { $0.options.sculptColor = RGBA(NSColor(value)) } }
                ), supportsOpacity: false)
                Text("The drop beats while music plays. On the orrery the inner bead rides the hours, the next the minutes, the outer the seconds.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            case .nextEvent, .battery, .unread, .system:
                EmptyView()
            }
            Button("Remove Widget", role: .destructive) {
                model.removeWidget(widget.id)
            }
        }
    }
}

extension WidgetOptionsSection {
    /// Graphite, Prism or Light, for the widgets drawn in tubes of light.
    var finishPicker: some View {
        Picker("Finish", selection: option(\.noirFinish, default: NoirFinish.graphite.rawValue)) {
            ForEach(NoirFinish.allCases) { Text($0.title).tag($0.rawValue) }
        }
    }

    func sizeTitle(_ size: WidgetSize) -> String {
        guard widget.surface == .desktop else { return size.title(on: widget.surface) }
        switch widget.kind {
        case .lyrics: return size == .small ? "Words" : "Cover and words"
        case .turntable: return size == .small ? "Record" : "Deck (large)"
        case .sculpture: return size == .small ? "Small" : "Large"
        case .bigClock, .wallClock: return size == .small ? "Large" : "Huge"
        default: return size.title(on: widget.surface)
        }
    }
}

/// Which coins a crypto widget shows, and in which currency.
private struct CryptoOptions: View {
    let widget: WidgetInstance
    @EnvironmentObject private var model: TactModel

    private var coins: [String] { model.widget(id: widget.id)?.options.cryptoCoins ?? CryptoService.defaultCoins }

    var body: some View {
        Picker("Currency", selection: Binding(
            get: { model.widget(id: widget.id)?.options.currency ?? CryptoService.defaultCurrency },
            set: { value in model.updateWidget(widget.id) { $0.options.currency = value } }
        )) {
            Text("US Dollar").tag("usd")
            Text("Euro").tag("eur")
            Text("Swiss Franc").tag("chf")
        }
        ForEach(CryptoService.coins, id: \.id) { coin in
            Toggle("\(coin.name) (\(coin.ticker))", isOn: Binding(
                get: { coins.contains(coin.id) },
                set: { on in
                    model.updateWidget(widget.id) { w in
                        var list = w.options.cryptoCoins ?? CryptoService.defaultCoins
                        if on, !list.contains(coin.id) { list.append(coin.id) }
                        if !on, list.count > 1 { list.removeAll { $0 == coin.id } }
                        w.options.cryptoCoins = list
                    }
                }
            ))
        }
    }
}

/// The volume widget's style and colours, as pictures.
private struct VolumeLookOptions: View {
    let widget: WidgetInstance
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var player: NowPlayingService
    @Environment(\.colorScheme) private var scheme

    private var options: WidgetOptions { model.widget(id: widget.id)?.options ?? widget.options }
    private var look: VolumeStyle { VolumeStyle(rawValue: options.volumeStyle ?? "") ?? .slider }
    private var colour: VolumeColour { VolumeColour(rawValue: options.volumeColour ?? "") ?? .automatic }

    private func palette(_ look: VolumeStyle, _ colour: VolumeColour) -> VolumePalette {
        VolumePalette.make(colour, look: look, accent: model.style(for: widget).accentTint,
                           artwork: player.info == nil ? nil : player.artwork, dark: scheme == .dark)
    }

    var body: some View {
        VolumeStylePicker(selected: look, palette: { palette($0, colour) }, paper: colour == .automatic) { value in
            model.updateWidget(widget.id) { $0.options.volumeStyle = value.rawValue }
        }
        .environment(\.tactStyle, model.style(for: widget))
        .padding(.vertical, 4)
        LabeledContent("Color") {
            VolumeColourPicker(selected: colour, palette: { palette(look, $0) }) { value in
                model.updateWidget(widget.id) { $0.options.volumeColour = value == .automatic ? nil : value.rawValue }
            }
        }
    }
}
