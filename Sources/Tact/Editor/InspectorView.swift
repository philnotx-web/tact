import SwiftUI
import AppKit

/// The right column. Edits one level of the style chain:
/// All → segment (Dock, Widgets or Menu bar) → a single widget.
struct InspectorView: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        let scope = model.inspectorScope
        VStack(spacing: 0) {
            InspectorHeader(scope: scope)
            Divider()
            Form {
                if let id = scope.widgetID, let widget = model.widget(id: id) {
                    WidgetOptionsSection(widget: widget)
                }
                StyleSections(scope: scope)
            }
            .formStyle(.grouped)
        }
    }
}

private struct InspectorHeader: View {
    let scope: StyleScope
    @EnvironmentObject private var model: TactModel

    private var icon: String {
        switch scope {
        case .global: return "square.stack.3d.down.right"
        case .segment(let surface): return surface.symbol
        case .widget(let id): return model.widget(id: id)?.kind.symbol ?? "square"
        }
    }

    private var title: String {
        switch scope {
        case .global: return "All surfaces"
        case .segment(let surface): return surface.title
        case .widget(let id): return model.widget(id: id)?.kind.title ?? "Widget"
        }
    }

    private var subtitle: String {
        switch scope {
        case .global:
            return "The base look. Segments and widgets can change it."
        case .segment(let surface):
            return "Changes here apply to \(surface.title) only."
        case .widget(let id):
            let surface = model.widget(id: id)?.surface.title ?? ""
            return "Changes here apply to this widget in \(surface)."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Picker("Level", selection: $model.inspectorLevel) {
                Text("All").tag(InspectorLevel.global)
                Text(model.currentSurface.title).tag(InspectorLevel.segment)
                if model.selectedWidgetID != nil {
                    Text("Widget").tag(InspectorLevel.widget)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(14)
    }
}

// MARK: - Style rows

/// One style property. Shows a dot when this level changes it; right-click to reset.
struct StyleRow<Value: Equatable, Control: View>: View {
    let title: String
    let scope: StyleScope
    let field: WritableKeyPath<StyleOverrides, Value?>
    let value: KeyPath<ResolvedStyle, Value>
    let control: (Binding<Value>) -> Control

    @EnvironmentObject private var model: TactModel

    init(
        _ title: String,
        scope: StyleScope,
        field: WritableKeyPath<StyleOverrides, Value?>,
        value: KeyPath<ResolvedStyle, Value>,
        @ViewBuilder control: @escaping (Binding<Value>) -> Control
    ) {
        self.title = title
        self.scope = scope
        self.field = field
        self.value = value
        self.control = control
    }

    private var binding: Binding<Value> {
        Binding(
            get: { model.overrides(for: scope)[keyPath: field] ?? model.inheritedStyle(for: scope)[keyPath: value] },
            set: { newValue in
                var overrides = model.overrides(for: scope)
                overrides[keyPath: field] = newValue
                model.setOverrides(overrides, for: scope)
            }
        )
    }

    var body: some View {
        let isSet = model.overrides(for: scope)[keyPath: field] != nil
        LabeledContent {
            control(binding)
        } label: {
            HStack(spacing: 6) {
                Text(title)
                if isSet {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 6, height: 6)
                        .help("Changed at this level. Right-click to reset.")
                }
            }
        }
        .contextMenu {
            Button("Reset to Inherited Value") { model.reset(field, for: scope) }
                .disabled(!isSet)
        }
    }
}

/// Binding<Color> on top of a Binding<RGBA>.
func colorBinding(_ binding: Binding<RGBA>) -> Binding<Color> {
    Binding(
        get: { binding.wrappedValue.color },
        set: { binding.wrappedValue = RGBA($0) }
    )
}

/// All style sections for a scope. Also used on the Appearance page.
struct StyleSections: View {
    let scope: StyleScope

    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var fonts: FontLibrary
    @EnvironmentObject private var wallpaper: WallpaperProvider

    private var levelName: String {
        switch scope {
        case .global: return "All"
        case .segment(let surface): return surface.title
        case .widget: return "Widget"
        }
    }

    var body: some View {
        let resolved = model.resolvedStyle(for: scope)

        Section("Material") {
            StyleRow("Material", scope: scope, field: \.material, value: \.material) { binding in
                Picker("Material", selection: binding) {
                    ForEach(SurfaceMaterial.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
            }
            switch resolved.material {
            case .glass:
                StyleRow("Glass", scope: scope, field: \.glassVariant, value: \.glassVariant) { binding in
                    Picker("Glass", selection: binding) {
                        ForEach(GlassVariant.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 150)
                }
            case .vibrancy:
                StyleRow("Blur", scope: scope, field: \.vibrancy, value: \.vibrancy) { binding in
                    Picker("Blur", selection: binding) {
                        ForEach(VibrancyKind.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                }
            case .solid, .paper, .metal, .lcd:
                StyleRow("Color", scope: scope, field: \.solidColor, value: \.solidColor) { binding in
                    ColorPicker("Color", selection: colorBinding(binding), supportsOpacity: true)
                        .labelsHidden()
                }
            case .gradient, .live:
                gradientRows
            case .holo:
                EmptyView()
            }
        }

        if resolved.material == .glass || resolved.material == .vibrancy {
            Section("Tint") {
                StyleRow("Tint", scope: scope, field: \.tintMode, value: \.tintMode) { binding in
                    Picker("Tint", selection: binding) {
                        ForEach(TintMode.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                }
                if resolved.tintMode == .color {
                    StyleRow("Tint color", scope: scope, field: \.tintColor, value: \.tintColor) { binding in
                        HStack(spacing: 8) {
                            Button {
                                if let color = wallpaper.averageColor { binding.wrappedValue = color }
                            } label: {
                                Image(systemName: "photo")
                            }
                            .buttonStyle(.borderless)
                            .help("Use the main color of your wallpaper")
                            .disabled(wallpaper.averageColor == nil)
                            ColorPicker("Tint color", selection: colorBinding(binding), supportsOpacity: false)
                                .labelsHidden()
                        }
                    }
                }
                if resolved.tintMode == .gradient {
                    gradientRows
                }
                if resolved.tintMode != .off {
                    StyleRow("Strength", scope: scope, field: \.tintStrength, value: \.tintStrength) { binding in
                        Slider(value: binding, in: 0.05...0.9)
                            .frame(width: 150)
                    }
                }
            }
        }

        Section("Shape") {
            StyleRow("Corner roundness", scope: scope, field: \.roundness, value: \.roundness) { binding in
                Slider(value: binding, in: 0...1.6)
                    .frame(width: 150)
            }
            StyleRow("Border", scope: scope, field: \.borderOpacity, value: \.borderOpacity) { binding in
                Slider(value: binding, in: 0...0.8)
                    .frame(width: 150)
            }
            StyleRow("Shadow", scope: scope, field: \.shadow, value: \.shadow) { binding in
                Toggle("Shadow", isOn: binding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
        }

        Section("Text") {
            StyleRow("Font", scope: scope, field: \.typeface, value: \.typeface) { binding in
                Picker("Font", selection: binding) {
                    ForEach(FontChoice.builtIns) { choice in
                        Text(choice.title).tag(choice)
                    }
                    if !fonts.imported.isEmpty {
                        Divider()
                        ForEach(fonts.imported) { font in
                            Text(font.family).tag(FontChoice.family(font.family))
                        }
                    }
                    Divider()
                    ForEach(fonts.families, id: \.self) { family in
                        Text(family).tag(FontChoice.family(family))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)
            }
            StyleRow("Text size", scope: scope, field: \.textScale, value: \.textScale) { binding in
                Slider(value: binding, in: 0.8...1.3)
                    .frame(width: 150)
            }
            StyleRow("Bold titles", scope: scope, field: \.boldTitles, value: \.boldTitles) { binding in
                Toggle("Bold titles", isOn: binding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
            StyleRow("Contrast", scope: scope, field: \.tone, value: \.tone) { binding in
                Picker("Contrast", selection: binding) {
                    ForEach(ContentTone.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
            }
        }

        Section {
            Button("Reset \(levelName) to Inherited Look") {
                model.setOverrides(StyleOverrides(), for: scope)
            }
            .disabled(model.overrides(for: scope).isEmpty)
        }
    }

    @ViewBuilder
    private var gradientRows: some View {
        StyleRow("From", scope: scope, field: \.gradientStart, value: \.gradientStart) { binding in
            ColorPicker("From", selection: colorBinding(binding), supportsOpacity: true)
                .labelsHidden()
        }
        StyleRow("To", scope: scope, field: \.gradientEnd, value: \.gradientEnd) { binding in
            ColorPicker("To", selection: colorBinding(binding), supportsOpacity: true)
                .labelsHidden()
        }
        StyleRow("Angle", scope: scope, field: \.gradientAngle, value: \.gradientAngle) { binding in
            HStack {
                Slider(value: binding, in: 0...360, step: 5)
                    .frame(width: 120)
                Text("\(Int(binding.wrappedValue))°")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
        }
    }
}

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
            case .claudeUsage:
                Button("Refresh Now") { ClaudeUsageService.shared.refresh() }
            case .nextEvent, .battery, .unread:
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

    private var coins: [String] { model.widget(id: widget.id)?.options.cryptoCoins ?? ["bitcoin"] }

    var body: some View {
        Picker("Currency", selection: Binding(
            get: { model.widget(id: widget.id)?.options.currency ?? "eur" },
            set: { value in model.updateWidget(widget.id) { $0.options.currency = value } }
        )) {
            Text("Euro").tag("eur")
            Text("US Dollar").tag("usd")
            Text("Swiss Franc").tag("chf")
        }
        ForEach(CryptoService.coins, id: \.id) { coin in
            Toggle("\(coin.name) (\(coin.ticker))", isOn: Binding(
                get: { coins.contains(coin.id) },
                set: { on in
                    model.updateWidget(widget.id) { w in
                        var list = w.options.cryptoCoins ?? ["bitcoin"]
                        if on, !list.contains(coin.id) { list.append(coin.id) }
                        if !on, list.count > 1 { list.removeAll { $0 == coin.id } }
                        w.options.cryptoCoins = list
                    }
                }
            ))
        }
    }
}
