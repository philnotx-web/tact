import SwiftUI
import AppKit

// MARK: - Widget options

struct WidgetOptionsSection: View {
    let widget: WidgetInstance
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var timer: FocusTimerService

    private func option<Value>(_ keyPath: WritableKeyPath<WidgetOptions, Value?>, default fallback: Value) -> Binding<Value> {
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
                        Text(size.title(on: widget.surface)).tag(size)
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
                Picker("Style", selection: option(\.eqStyle, default: EqualizerStyle.led.rawValue)) {
                    ForEach(EqualizerStyle.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Follow the real sound", isOn: option(\.eqLive, default: true))
            case .claudeUsage:
                Button("Refresh Now") { ClaudeUsageService.shared.refresh() }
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
                Picker("Style", selection: option(\.volumeStyle, default: VolumeStyle.slider.rawValue)) {
                    ForEach(VolumeStyle.allCases) { Text($0.title).tag($0.rawValue) }
                }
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
            case .nextEvent, .battery, .unread, .system:
                EmptyView()
            }
            Button("Remove Widget", role: .destructive) {
                model.removeWidget(widget.id)
            }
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
