import SwiftUI
import AppKit

// MARK: - Volume

/// How the volume widget looks.
enum VolumeStyle: String, Codable, CaseIterable, Identifiable {
    /// A bar that fills up, like Control Center: drag it straight.
    case slider
    /// Bars that rise in steps.
    case steps
    /// A rotary knob.
    case knob

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slider: return "Slider"
        case .steps: return "Steps"
        case .knob: return "Knob"
        }
    }
}

struct VolumeWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var volume: VolumeService
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var appVolumes = AppVolumeService.shared
    @Environment(\.tactStyle) private var style
    /// On the real Dock the tile is a control: drag it to change the volume.
    @Environment(\.liveTile) private var liveTile
    @State private var knobStart: Double?

    private var look: VolumeStyle { VolumeStyle(rawValue: widget.options.volumeStyle ?? "") ?? .slider }

    // MARK: What it controls

    /// nil: the whole Mac. Otherwise the bundle id of one app (Music, Brave …).
    private var target: String? { widget.options.volumeTarget }

    private var targetValue: Double {
        target.map { appVolumes.level(for: $0) } ?? volume.volume
    }

    private var targetMuted: Bool {
        target == nil ? volume.muted : targetValue <= 0
    }

    private var adjustable: Bool {
        target == nil ? volume.adjustable : appVolumes.isSupported || AppVolumeService.scriptable.contains(target ?? "")
    }

    private func setLevel(_ value: Double) {
        if let target { appVolumes.set(value, for: target) } else { volume.set(value) }
    }

    /// For a drag: the sound changes with every move, and the fill, the knob
    /// and the number follow the pointer at once, without easing after it.
    private func setLevelLive(_ value: Double) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { setLevel(value) }
    }

    private func toggleMute() {
        if let target { appVolumes.toggleMute(target) } else { volume.toggleMute() }
    }

    private func nudge(_ delta: Double) {
        setLevel(targetValue + delta)
    }

    private var level: Double { targetMuted ? 0 : min(max(targetValue, 0), 1) }
    private var percent: String { targetMuted ? "Muted" : Self.percent(targetValue) }
    private var symbol: String { Self.speakerSymbol(level, muted: targetMuted) }
    private var targetName: String { VolumeTargets.name(of: target) }

    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    static func speakerSymbol(_ level: Double, muted: Bool) -> String {
        if muted || level <= 0 { return "speaker.slash.fill" }
        switch level {
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    /// The little sign of what is being changed: the speaker for the whole Mac,
    /// the app's icon for one app.
    @ViewBuilder
    private func targetGlyph(_ size: CGFloat) -> some View {
        if let target {
            Image(nsImage: VolumeTargets.icon(for: target))
                .resizable()
                .frame(width: size * 1.25, height: size * 1.25)
                .opacity(targetMuted ? 0.45 : 1)
        } else {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
        }
    }

    /// Whether this widget shows app levels or the app list, which then follow
    /// what plays (looked at once a second).
    private var followsApps: Bool {
        target != nil || form == .card || (form == .desktop && widget.size == .medium)
    }

    var body: some View {
        content
            .onAppear { if followsApps { appVolumes.addViewer() } }
            .onDisappear { if followsApps { appVolumes.removeViewer() } }
            .onChange(of: followsApps) { _, follows in
                if follows { appVolumes.addViewer() } else { appVolumes.removeViewer() }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch form {
        case .desktop:
            Group {
                if widget.size == .small { small } else { medium }
            }
            .overlay { ScrollWheelCatcher { nudge($0) } }
        case .tile(let side):
            Group {
                if widget.size == .small { tile(side) } else { wideTile(side) }
            }
            .overlay { ScrollWheelCatcher { nudge($0) } }
        case .card:
            card
        }
    }

    // MARK: Controls

    /// The volume being controlled, drawn in the widget's style. `axis` is the slider's direction.
    @ViewBuilder
    private func control(_ axis: Axis, steps: Int = 12, interactive: Bool = true) -> some View {
        let enabled = interactive && adjustable
        switch look {
        case .slider:
            LevelFill(level: level, tint: style.accentTint, axis: axis, corner: axis == .vertical ? 16 : nil) {
                targetGlyph(15)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: axis == .vertical ? .bottom : .leading)
                    .padding(axis == .vertical ? .bottom : .leading, 12)
            }
            .levelDrag(axis, enabled: enabled) { setLevelLive($0) }
        case .steps:
            VolumeSteps(level: level, tint: style.accentTint, count: steps)
                .levelDrag(.horizontal, enabled: enabled) { setLevelLive($0) }
        case .knob:
            VolumeKnob(
                value: targetValue,
                muted: targetMuted,
                tint: style.accentTint,
                interactive: enabled,
                onChange: { setLevelLive($0) },
                onTap: { toggleMute() }
            )
        }
    }

    private var bigPercent: some View {
        Text(percent)
            .font(style.font(targetMuted ? 22 : 32, .semibold))
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var caption: some View {
        HStack(spacing: 5) {
            if let target {
                Image(nsImage: VolumeTargets.icon(for: target))
                    .resizable()
                    .frame(width: 13, height: 13)
            } else {
                Image(systemName: "speaker.wave.2")
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(targetName)
                .font(style.titleFont(11))
                .lineLimit(1)
        }
        .foregroundStyle(.secondary)
    }

    private var muteButton: some View {
        Button {
            toggleMute()
        } label: {
            Image(systemName: targetMuted ? "speaker.slash.fill" : "speaker.fill")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 22)
        }
        .buttonStyle(.plain)
        .background(Capsule().fill(Color.primary.opacity(targetMuted ? 0.16 : 0.08)))
        .help(targetMuted ? "Unmute" : "Mute")
    }

    private func choose(_ id: String?) {
        withAnimation(.snappy(duration: 0.25)) {
            model.updateWidget(widget.id) { $0.options.volumeTarget = id }
        }
        appVolumes.refreshNow()
    }

    // MARK: Desktop

    @ViewBuilder
    private var small: some View {
        switch look {
        case .slider:
            HStack(spacing: 14) {
                control(.vertical)
                    .frame(width: 54)
                VStack(alignment: .leading, spacing: 3) {
                    caption
                    Spacer(minLength: 0)
                    bigPercent
                    Text(volume.deviceName)
                        .font(style.font(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
        case .steps:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    caption
                    Spacer()
                    muteButton
                }
                Spacer(minLength: 0)
                bigPercent
                control(.horizontal)
                    .frame(height: 48)
            }
            .padding(14)
        case .knob:
            VStack(spacing: 8) {
                control(.horizontal)
                HStack(spacing: 5) {
                    if target != nil { targetGlyph(11) }
                    Text(percent)
                        .font(style.font(13, .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            masterBlock
                .frame(width: 118)
            VStack(alignment: .leading, spacing: 6) {
                Text("Controls")
                    .font(style.titleFont(11))
                    .foregroundStyle(.secondary)
                VolumeTargetList(selected: target, limit: 4, onSelect: choose)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var masterBlock: some View {
        switch look {
        case .slider:
            HStack(spacing: 10) {
                control(.vertical)
                    .frame(width: 50)
                VStack(alignment: .leading, spacing: 2) {
                    caption
                    Spacer(minLength: 0)
                    Text(percent)
                        .font(style.font(targetMuted ? 15 : 22, .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        case .steps:
            VStack(alignment: .leading, spacing: 6) {
                caption
                Spacer(minLength: 0)
                Text(percent)
                    .font(style.font(targetMuted ? 15 : 24, .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                control(.horizontal, steps: 10)
                    .frame(height: 52)
            }
        case .knob:
            VStack(spacing: 6) {
                control(.horizontal)
                HStack(spacing: 5) {
                    if target != nil { targetGlyph(11) }
                    Text(percent)
                        .font(style.font(13, .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                caption
                Spacer()
                Text(volume.deviceName)
                    .font(style.font(11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            VolumeTargetPicker(selected: target, onSelect: choose)
            cardMaster
            if let target, !AppVolumeService.scriptable.contains(target), appVolumes.access == .denied {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Allow “System Audio Recording” for Tact to change \(targetName) on its own.")
                        .font(style.font(12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Settings") { appVolumes.openPrivacySettings() }
                        .controlSize(.small)
                }
            }
            HStack {
                Picker("Style", selection: Binding(
                    get: { look },
                    set: { value in
                        withAnimation(.snappy(duration: 0.25)) {
                            model.updateWidget(widget.id) { $0.options.volumeStyle = value.rawValue }
                        }
                    }
                )) {
                    ForEach(VolumeStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 190)
                Spacer()
                muteButton
            }
        }
        .padding(16)
    }

    @ViewBuilder
    private var cardMaster: some View {
        switch look {
        case .slider:
            LevelFill(level: level, tint: style.accentTint, axis: .horizontal) {
                HStack {
                    targetGlyph(14)
                    Spacer()
                    Text(percent)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .font(.system(size: 14, weight: .semibold))
                .padding(.horizontal, 14)
            }
            .levelDrag(.horizontal, enabled: adjustable) { setLevelLive($0) }
            .frame(height: 38)
        case .steps:
            HStack(alignment: .bottom, spacing: 14) {
                control(.horizontal, steps: 14)
                    .frame(height: 56)
                Text(percent)
                    .font(style.font(22, .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .frame(width: 70, alignment: .trailing)
            }
        case .knob:
            HStack(spacing: 18) {
                control(.horizontal)
                    .frame(width: 112, height: 112)
                VStack(alignment: .leading, spacing: 4) {
                    Text(percent)
                        .font(style.font(28, .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("Drag up or right, click to mute")
                        .font(style.font(11))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Dock

    @ViewBuilder
    private func tile(_ side: CGFloat) -> some View {
        switch look {
        case .slider:
            LevelFill(level: level, tint: style.accentTint, axis: .vertical, corner: style.radius(side * 0.225), track: false) {
                targetGlyph(side * 0.3)
            }
            .tileDrag(.vertical, enabled: tileDragEnabled) { setLevelLive($0) }
        case .steps:
            VolumeSteps(level: level, tint: style.accentTint, count: 5)
                .padding(side * 0.2)
                .overlay(alignment: .topLeading) { tileBadge(side) }
                .tileDrag(.horizontal, enabled: tileDragEnabled) { setLevelLive($0) }
        case .knob:
            control(.horizontal, interactive: false)
                .padding(side * 0.1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottomTrailing) { tileBadge(side) }
                .overlay { knobDrag }
        }
    }

    /// In a corner of a steps or knob tile: what the tile changes.
    private func tileBadge(_ side: CGFloat) -> some View {
        targetGlyph(side * 0.16)
            .foregroundStyle(.secondary)
            .padding(side * 0.08)
    }

    private var tileDragEnabled: Bool { liveTile && adjustable }

    /// On a tile the knob turns with any drag: up or right turns it up.
    @ViewBuilder
    private var knobDrag: some View {
        if tileDragEnabled {
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            let start = knobStart ?? targetValue
                            if knobStart == nil { knobStart = targetValue }
                            let delta = Double(value.translation.width - value.translation.height) / 120
                            setLevelLive(start + delta)
                        }
                        .onEnded { _ in knobStart = nil }
                )
        }
    }

    @ViewBuilder
    private func wideTile(_ side: CGFloat) -> some View {
        switch look {
        case .slider:
            LevelFill(level: level, tint: style.accentTint, axis: .horizontal, corner: style.radius(side * 0.225), track: false) {
                HStack {
                    targetGlyph(max(11, side * 0.24))
                    Spacer()
                    Text(percent)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .font(.system(size: max(11, side * 0.24), weight: .semibold))
                .padding(.horizontal, side * 0.2)
            }
            .tileDrag(.horizontal, enabled: tileDragEnabled) { setLevelLive($0) }
        case .steps:
            HStack(spacing: side * 0.14) {
                targetGlyph(max(10, side * 0.2))
                    .foregroundStyle(.secondary)
                VolumeSteps(level: level, tint: style.accentTint, count: 7)
                    .frame(height: side * 0.5)
                    .tileDrag(.horizontal, enabled: tileDragEnabled) { setLevelLive($0) }
                Text(percent)
                    .font(style.titleFont(max(11, side * 0.24)))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, side * 0.16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .knob:
            HStack(spacing: side * 0.14) {
                control(.horizontal, interactive: false)
                    .frame(width: side * 0.78, height: side * 0.78)
                VStack(alignment: .leading, spacing: 1) {
                    Text(percent)
                        .font(style.titleFont(max(11, side * 0.24)))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    HStack(spacing: 3) {
                        if target != nil { targetGlyph(max(8, side * 0.13)) }
                        Text(targetName)
                            .font(style.font(max(9, side * 0.16)))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, side * 0.12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay { knobDrag }
        }
    }
}

// MARK: - What it controls

/// The choices for what a volume widget changes: the whole Mac or one app.
enum VolumeTargets {
    static func name(of id: String?) -> String {
        guard let id else { return "System" }
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first, let name = app.localizedName {
            return name
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return id
    }

    private static var icons: [String: NSImage] = [:]

    static func icon(for id: String) -> NSImage {
        if let cached = icons[id] { return cached }
        let image = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSWorkspace.shared.icon(for: .application)
        icons[id] = image
        return image
    }

    /// System first, then the apps that use sound; the chosen app stays in the
    /// list while it isn't running.
    @MainActor
    static func choices(including selected: String?) -> [String?] {
        var ids: [String?] = [nil]
        let apps = AppVolumeService.shared.audioApps.map(\.id)
        ids += apps.map { Optional($0) }
        if let selected, !apps.contains(selected) { ids.append(selected) }
        return ids
    }

    /// "Controls" for a volume widget's right-click menu.
    @MainActor
    static func menuItem(selected: String?, onSelect: @escaping (String?) -> Void) -> NSMenuItem {
        AppVolumeService.shared.refreshNow()
        let submenu = NSMenu()
        for id in choices(including: selected) {
            let item = ClosureMenuItem(name(of: id)) { onSelect(id) }
            item.state = id == selected ? .on : .off
            if let id {
                let image = icon(for: id).copy() as! NSImage
                image.size = NSSize(width: 16, height: 16)
                item.image = image
            } else {
                item.image = NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: nil)
            }
            submenu.addItem(item)
            if id == nil, choices(including: selected).count > 1 { submenu.addItem(.separator()) }
        }
        let item = NSMenuItem(title: "Controls", action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }
}

/// A row of choices in the card: the speaker for the whole Mac, then app icons.
struct VolumeTargetPicker: View {
    let selected: String?
    let onSelect: (String?) -> Void

    @ObservedObject private var service = AppVolumeService.shared
    @Environment(\.tactStyle) private var style

    var body: some View {
        let choices = VolumeTargets.choices(including: selected)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(choices, id: \.self) { id in
                    Button {
                        onSelect(id)
                    } label: {
                        Group {
                            if let id {
                                Image(nsImage: VolumeTargets.icon(for: id))
                                    .resizable()
                                    .frame(width: 22, height: 22)
                            } else {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .frame(width: 22, height: 22)
                            }
                        }
                        .padding(5)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(id == selected ? style.accentTint.opacity(0.28) : Color.primary.opacity(0.06))
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(id == selected ? style.accentTint : .clear, lineWidth: 1.5)
                        }
                        .overlay(alignment: .bottomTrailing) {
                            if let id, service.apps.contains(where: { $0.id == id && $0.playing }) {
                                Circle()
                                    .fill(style.accentTint)
                                    .frame(width: 6, height: 6)
                                    .offset(x: -3, y: -3)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(VolumeTargets.name(of: id))
                }
            }
        }
    }
}

/// The choices as rows, for the wide desktop widget: icon, name and level.
struct VolumeTargetList: View {
    let selected: String?
    let limit: Int
    let onSelect: (String?) -> Void

    @ObservedObject private var service = AppVolumeService.shared
    @EnvironmentObject private var volume: VolumeService
    @Environment(\.tactStyle) private var style

    var body: some View {
        let choices = Array(VolumeTargets.choices(including: selected).prefix(limit))
        VStack(alignment: .leading, spacing: 2) {
            ForEach(choices, id: \.self) { id in
                let value = id.map { service.level(for: $0) } ?? (volume.muted ? 0 : volume.volume)
                Button {
                    onSelect(id)
                } label: {
                    HStack(spacing: 7) {
                        Group {
                            if let id {
                                Image(nsImage: VolumeTargets.icon(for: id))
                                    .resizable()
                                    .frame(width: 16, height: 16)
                            } else {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .frame(width: 16, height: 16)
                            }
                        }
                        Text(VolumeTargets.name(of: id))
                            .font(style.font(11, id == selected ? .semibold : .regular))
                            .lineLimit(1)
                        if let id, service.apps.contains(where: { $0.id == id && $0.playing }) {
                            Image(systemName: "waveform")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(style.accentTint)
                        }
                        Spacer(minLength: 4)
                        Text(VolumeWidget.percent(value))
                            .font(style.font(10))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(id == selected ? style.accentTint.opacity(0.25) : .clear)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Pieces

/// A container that fills up: from the bottom, or from the left. The label is
/// drawn twice, so it stays readable on the track and on the fill.
struct LevelFill<Label: View>: View {
    let level: Double
    let tint: Color
    var axis: Axis = .vertical
    /// nil: a capsule.
    var corner: CGFloat? = nil
    /// The empty part shows as a light track. Off on a tile, which has its own surface.
    var track = true
    @ViewBuilder var label: () -> Label

    var body: some View {
        GeometryReader { geo in
            let vertical = axis == .vertical
            let length = vertical ? geo.size.height : geo.size.width
            let fill = length * min(max(level, 0), 1)
            let shape = corner.map { AnyShape(RoundedRectangle(cornerRadius: $0, style: .continuous)) } ?? AnyShape(Capsule())
            ZStack(alignment: vertical ? .bottom : .leading) {
                if track { shape.fill(Color.primary.opacity(0.1)) }
                Rectangle()
                    .fill(tint.gradient)
                    .frame(width: vertical ? nil : fill, height: vertical ? fill : nil)
                label()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                label()
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mask(alignment: vertical ? .bottom : .leading) {
                        Rectangle().frame(width: vertical ? nil : fill, height: vertical ? fill : nil)
                    }
            }
            .clipShape(shape)
            // A drag sets the level directly; anything else eases in.
            .transaction { if $0.disablesAnimations { $0.animation = nil } }
            .animation(.smooth(duration: 0.16), value: level)
        }
    }
}

/// Bars that rise from left to right; the ones up to the level light up.
struct VolumeSteps: View {
    let level: Double
    let tint: Color
    var count = 12

    var body: some View {
        GeometryReader { geo in
            let spacing = max(1.5, geo.size.width * 0.03)
            let width = max(1, (geo.size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
            let lit = min(max(level, 0), 1) * Double(count)
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(0..<count, id: \.self) { index in
                    let height = geo.size.height * (0.24 + 0.76 * CGFloat(index + 1) / CGFloat(count))
                    let amount = min(max(lit - Double(index), 0), 1)
                    RoundedRectangle(cornerRadius: min(width, height) * 0.32, style: .continuous)
                        .fill(Color.primary.opacity(0.12))
                        .overlay {
                            RoundedRectangle(cornerRadius: min(width, height) * 0.32, style: .continuous)
                                .fill(tint.gradient)
                                .opacity(amount)
                        }
                        .frame(width: width, height: height)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            // A drag sets the level directly; anything else eases in.
            .transaction { if $0.disablesAnimations { $0.animation = nil } }
            .animation(.smooth(duration: 0.16), value: level)
        }
    }
}

/// A rotary knob: 270° of travel, the level as an arc around it.
struct VolumeKnob: View {
    let value: Double
    let muted: Bool
    var tint: Color = .accentColor
    var interactive = true
    var onChange: (Double) -> Void = { _ in }
    var onTap: () -> Void = {}

    @State private var dragStart: Double?

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            let line = max(2, d * 0.075)
            let inset = line * 2.1
            let level = muted ? 0 : min(max(value, 0), 1)
            ZStack {
                KnobArc(progress: 1)
                    .stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: line, lineCap: .round))
                KnobArc(progress: level)
                    .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    // A drag sets the level directly; anything else eases in.
                    .transaction { if $0.disablesAnimations { $0.animation = nil } }
                    .animation(.spring(response: 0.3, dampingFraction: 0.85), value: level)
                Circle()
                    .fill(LinearGradient(
                        colors: [Color.primary.opacity(0.16), Color.primary.opacity(0.04)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.25), radius: d * 0.04, y: d * 0.02)
                    .padding(inset)
                Capsule()
                    .fill(muted ? Color.secondary : tint)
                    .frame(width: max(1.5, d * 0.045), height: d * 0.15)
                    .offset(y: -(d / 2 - inset - d * 0.12))
                    .rotationEffect(.degrees(-135 + 270 * level))
                    // A drag sets the level directly; anything else eases in.
                    .transaction { if $0.disablesAnimations { $0.animation = nil } }
                    .animation(.spring(response: 0.3, dampingFraction: 0.85), value: level)
            }
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay {
            if interactive {
                // Up or right turns it up; a click without moving mutes.
                PointerArea(
                    onPress: { _ in dragStart = value },
                    onDrag: { _, moved in
                        let start = dragStart ?? value
                        let delta = Double(moved.width - moved.height) / 180
                        onChange(min(max(start + delta, 0), 1))
                    },
                    onRelease: { _, moved in
                        dragStart = nil
                        if !moved { onTap() }
                    }
                )
                .clipShape(Circle())
            }
        }
    }
}

/// The knob's track: from bottom left over the top to bottom right.
struct KnobArc: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width, rect.height) / 2
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: radius,
            startAngle: .degrees(135),
            endAngle: .degrees(135 + 270 * min(max(progress, 0), 1)),
            clockwise: false
        )
        return path
    }
}

private struct LiveTileKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True for a widget tile on the real Dock, where dragging uses the widget
    /// instead of moving it.
    var liveTile: Bool {
        get { self[LiveTileKey.self] }
        set { self[LiveTileKey.self] = newValue }
    }
}

extension View {
    /// For a Dock tile: a drag sets the level to where the pointer is along the
    /// axis. A click without moving still reaches the tile (it opens the card).
    func tileDrag(_ axis: Axis, enabled: Bool, onChange: @escaping (Double) -> Void) -> some View {
        overlay {
            if enabled {
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 2, coordinateSpace: .local)
                                .onChanged { value in
                                    let point = value.location
                                    let raw = axis == .horizontal
                                        ? point.x / max(geo.size.width, 1)
                                        : 1 - point.y / max(geo.size.height, 1)
                                    onChange(min(max(Double(raw), 0), 1))
                                }
                        )
                }
            }
        }
    }

    /// Sets a level from where the pointer is along the axis: click to jump,
    /// drag to slide. Dragging here never moves the widget.
    func levelDrag(_ axis: Axis, enabled: Bool = true, onChange: @escaping (Double) -> Void) -> some View {
        overlay {
            if enabled {
                GeometryReader { geo in
                    let size = geo.size
                    let level = { (point: CGPoint) -> Double in
                        let value = axis == .horizontal
                            ? point.x / max(size.width, 1)
                            : 1 - point.y / max(size.height, 1)
                        return min(max(Double(value), 0), 1)
                    }
                    PointerArea(
                        onPress: { onChange(level($0)) },
                        onDrag: { point, _ in onChange(level(point)) }
                    )
                }
            }
        }
    }
}

/// Takes the pointer for a control inside a widget: dragging changes the control
/// instead of moving the widget (⌥-drag still moves it). Coordinates are from
/// the top left.
struct PointerArea: NSViewRepresentable {
    var onPress: (CGPoint) -> Void = { _ in }
    var onDrag: (CGPoint, CGSize) -> Void = { _, _ in }
    var onRelease: (CGPoint, Bool) -> Void = { _, _ in }

    func makeNSView(context: Context) -> AreaView {
        let view = AreaView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: AreaView, context: Context) {
        view.onPress = onPress
        view.onDrag = onDrag
        view.onRelease = onRelease
    }

    final class AreaView: NSView {
        var onPress: (CGPoint) -> Void = { _ in }
        var onDrag: (CGPoint, CGSize) -> Void = { _, _ in }
        var onRelease: (CGPoint, Bool) -> Void = { _, _ in }

        private var start: CGPoint?
        private var moved = false
        private var passing = false

        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.option) {
                passing = true
                super.mouseDown(with: event)
                return
            }
            let point = convert(event.locationInWindow, from: nil)
            start = point
            moved = false
            onPress(point)
        }

        override func mouseDragged(with event: NSEvent) {
            if passing { super.mouseDragged(with: event); return }
            guard let start else { return }
            let point = convert(event.locationInWindow, from: nil)
            if hypot(point.x - start.x, point.y - start.y) > 2 { moved = true }
            onDrag(point, CGSize(width: point.x - start.x, height: point.y - start.y))
        }

        override func mouseUp(with event: NSEvent) {
            if passing {
                passing = false
                super.mouseUp(with: event)
                return
            }
            guard start != nil else { return }
            onRelease(convert(event.locationInWindow, from: nil), moved)
            start = nil
        }
    }
}

/// Catches only scroll-wheel events and lets clicks and drags through.
struct ScrollWheelCatcher: NSViewRepresentable {
    let onScroll: (Double) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onScroll = onScroll
    }

    final class CatcherView: NSView {
        var onScroll: ((Double) -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .scrollWheel ? super.hitTest(point) : nil
        }

        override func scrollWheel(with event: NSEvent) {
            // Scrolling up turns it up, whichever way the trackpad is set.
            let raw = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
            onScroll?(Double(raw) / (event.hasPreciseScrollingDeltas ? 400 : 25))
        }
    }
}
