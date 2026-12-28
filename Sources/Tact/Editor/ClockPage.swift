import SwiftUI
import AppKit

// MARK: - Clock
//
// The Lock Screen editor of the iPhone, for the clock on the desktop: a large preview
// of your screen with the clock where it is (drag it there, it snaps to the middle),
// fonts as tiles showing "12", sliders for weight, width and size, numerals, the finish
// and colour, and how the lines around the time read.

struct ClockPage: View {
    @EnvironmentObject private var model: TactModel

    private var clock: Binding<LockClockSettings> { $model.config.lockClock }

    var body: some View {
        StudioCard {
            DividedStack {
                StudioToggle(title: "Show the clock on your desktop",
                             caption: "Behind your windows, like the time on the Lock Screen. Drag it to move it, pinch on the trackpad to resize it.",
                             isOn: clock.isEnabled)
                StudioToggle(title: "Lock position and size",
                             caption: "Dragging and pinching leave the clock where it is. The settings here still change it.",
                             isOn: clock.locked)
            }
        }
        ClockPreview()
        ClockStylesSection()
        ClockTextureSection()
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 18) {
                FontSection()
                NumeralsSection()
            }
            VStack(alignment: .leading, spacing: 18) {
                ColourSection()
                LayoutSection()
            }
        }
    }
}

// MARK: Preview

/// Your screen in small: the wallpaper, and the clock where it is on the desktop.
private struct ClockPreview: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var wallpaper: WallpaperProvider
    @ObservedObject private var backdrop = DesktopBackdrop.shared
    @State private var dragStart: CodablePoint?
    @State private var hovering = false

    private var screen: NSRect { NSScreen.screens.first?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080) }

    var body: some View {
        let settings = model.config.lockClock
        let screen = screen
        GeometryReader { geo in
            let scale = geo.size.width / screen.width
            let rect = LockClockController.frame(for: settings)
            ZStack(alignment: .topLeading) {
                if let image = wallpaper.image {
                    Image(nsImage: image)
                        .fillsFrame()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    LinearGradient(colors: [Color(white: 0.2), Color(white: 0.08)], startPoint: .top, endPoint: .bottom)
                }
                TimelineView(.everyMinute) { context in
                    LockClockFace(
                        settings: settings,
                        date: DemoStage.time(context.date),
                        rect: rect,
                        layer: backdrop.layer(for: rect),
                        vibrant: LockClockFace.vibrant(from: wallpaper.averageColor),
                        info: LockClockFace.info(settings.info, now: context.date)
                    )
                    .opacity(settings.isEnabled ? 1 : 0.45)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 10 / max(scale, 0.01), style: .continuous)
                        .strokeBorder(Color.white.opacity(hovering || dragStart != nil ? 0.7 : 0), style: StrokeStyle(lineWidth: 1.5 / max(scale, 0.01), dash: [6 / max(scale, 0.01), 4 / max(scale, 0.01)]))
                }
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: rect.width * scale, height: rect.height * scale, alignment: .topLeading)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .gesture(drag(scale: scale, rect: rect))
                // Moved last, so that the clock can be grabbed where you see it.
                .offset(x: (rect.minX - screen.minX) * scale, y: (screen.maxY - rect.maxY) * scale)
                // Guides for the middle of the screen while dragging.
                if dragStart != nil {
                    Rectangle().fill(Color.yellow.opacity(0.7)).frame(width: 1, height: geo.size.height)
                        .offset(x: geo.size.width / 2)
                        .opacity(abs(rect.midX - screen.midX) < 1 ? 1 : 0)
                }
                // The menu bar, for orientation.
                Rectangle().fill(Color.black.opacity(0.25)).frame(height: max(4, 24 * scale))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .aspectRatio(screen.width / max(screen.height, 1), contentMode: .fit)
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7)
        }
        .overlay(alignment: .topTrailing) {
            if model.config.lockClock.locked {
                Label("Locked", systemImage: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .padding(12)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if !model.config.lockClock.isEnabled {
                previewButton("Show on Desktop", symbol: "eye", strong: true) {
                    withAnimation(.snappy) { model.config.lockClock.isEnabled = true }
                }
                .padding(12)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 8) {
                previewButton("Top", symbol: "rectangle.topthird.inset.filled") { place(top: true) }
                previewButton("Centre", symbol: "rectangle.center.inset.filled") { place(top: false) }
            }
            .padding(12)
        }
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }

    private func previewButton(_ title: String, symbol: String, strong: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(strong ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.ultraThinMaterial)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    private func place(top: Bool) {
        var clock = model.config.lockClock
        let size = clock.layoutSize
        guard let area = NSScreen.screens.first?.visibleFrame else { return }
        let y = top ? area.maxY - 30 - size.height : area.midY - size.height / 2
        clock.origin = CodablePoint(x: Double(area.midX - size.width / 2), y: Double(y))
        withAnimation(.snappy) { model.config.lockClock = clock }
    }

    private func drag(scale: CGFloat, rect: NSRect) -> some Gesture {
        // Measured in the window: the clock itself moves along under the pointer.
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                guard !model.config.lockClock.locked else { return }
                let start = dragStart ?? CodablePoint(x: Double(rect.minX), y: Double(rect.minY))
                if dragStart == nil { dragStart = start }
                var x = start.x + Double(value.translation.width / scale)
                let y = start.y - Double(value.translation.height / scale)
                // Snap to the middle of the screen.
                let midX = Double(screen.midX) - Double(rect.width) / 2
                if abs(x - midX) < 14 / Double(scale) * 0.5 { x = midX }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { model.config.lockClock.origin = CodablePoint(x: x, y: y) }
            }
            .onEnded { _ in dragStart = nil }
    }
}

// MARK: Font

private struct FontSection: View {
    @EnvironmentObject private var model: TactModel
    private var clock: Binding<LockClockSettings> { $model.config.lockClock }

    private static let families: [String] = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }

    var body: some View {
        StudioCard(title: "Font") {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(LockClockFont.allCases.filter { $0 != .custom }) { font in
                        tile(for: font)
                    }
                    moreTile
                }
                weightRow
                if model.config.lockClock.font.hasWidth {
                    sliderRow("Width", value: clock.width,
                              low: Image(systemName: "arrow.right.and.line.vertical.and.arrow.left").font(.system(size: 11, weight: .medium)),
                              high: Image(systemName: "arrow.left.and.line.vertical.and.arrow.right").font(.system(size: 13, weight: .semibold)))
                }
                sliderRow("Size", value: Binding(
                    get: { (model.config.lockClock.size - LockClockSettings.sizes.lowerBound) / (LockClockSettings.sizes.upperBound - LockClockSettings.sizes.lowerBound) },
                    set: { model.config.lockClock.size = (LockClockSettings.sizes.lowerBound + $0 * (LockClockSettings.sizes.upperBound - LockClockSettings.sizes.lowerBound)).rounded() }
                ), low: Image(systemName: "textformat.size.smaller"), high: Image(systemName: "textformat.size.larger"),
                          value: "\(Int(model.config.lockClock.size)) pt")
            }
        }
    }

    private func sample(_ font: LockClockFont, family: String? = nil) -> Font {
        var settings = model.config.lockClock
        settings.font = font
        settings.family = family
        return Font(settings.nsFont(size: 26))
    }

    private func tile(for font: LockClockFont) -> some View {
        let selected = model.config.lockClock.font == font
        return Button {
            withAnimation(.snappy) { model.config.lockClock.font = font }
        } label: {
            FontTileLabel(sample: Text(model.config.lockClock.numerals.convert("12")).font(sample(font)), title: font.title, selected: selected)
        }
        .buttonStyle(.plain)
    }

    private var moreTile: some View {
        let selected = model.config.lockClock.font == .custom
        return Menu {
            ForEach(Self.families, id: \.self) { family in
                Button(family) {
                    model.config.lockClock.family = family
                    model.config.lockClock.font = .custom
                }
            }
        } label: {
            FontTileLabel(sample: Text("Aa").font(selected ? sample(.custom, family: model.config.lockClock.family) : .system(size: 22, weight: .regular)),
                          title: selected ? (model.config.lockClock.family ?? "More") : "More", selected: selected)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
    }

    private var weightRow: some View {
        sliderRow("Weight", value: clock.weight,
                  low: Text("A").font(.system(size: 12, weight: .ultraLight)),
                  high: Text("A").font(.system(size: 16, weight: .black)))
    }

    private func sliderRow<Low: View, High: View>(_ title: String, value: Binding<Double>, low: Low, high: High, value text: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.system(size: 13))
                Spacer()
                if let text { Text(text).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary) }
            }
            HStack(spacing: 10) {
                low.foregroundStyle(.secondary).frame(width: 20)
                Slider(value: value, in: 0...1).controlSize(.small)
                high.foregroundStyle(.secondary).frame(width: 20)
            }
        }
    }
}

/// A font tile: the sample large, its name small, a ring when it is the one.
private struct FontTileLabel: View {
    let sample: Text
    let title: String
    let selected: Bool
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            sample
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(height: 34)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(selected ? 0.12 : (hovering ? 0.08 : 0.05))))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? Color.accentColor : Color.white.opacity(0.06), lineWidth: selected ? 2 : 0.6))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

// MARK: Numerals

private struct NumeralsSection: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        StudioCard(title: "Numerals") {
            HStack(spacing: 8) {
                ForEach(LockClockNumerals.allCases) { numerals in
                    let selected = model.config.lockClock.numerals == numerals
                    Button {
                        withAnimation(.snappy) { model.config.lockClock.numerals = numerals }
                    } label: {
                        FontTileLabel(sample: Text(numerals.convert("12")).font(Font(model.config.lockClock.nsFont(size: 24))),
                                      title: numerals.title, selected: selected)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: Colour

private struct ColourSection: View {
    @EnvironmentObject private var model: TactModel
    private var clock: Binding<LockClockSettings> { $model.config.lockClock }

    private static let swatches: [UInt32] = [0xFFFFFF, 0xFF6B9A, 0xFF453A, 0xFF9F0A, 0xFFD60A, 0x30D158, 0x63E6E2, 0x40C8E0, 0x0A84FF, 0x5E5CE6, 0xBF5AF2]

    var body: some View {
        StudioCard(title: "Colour") {
            VStack(alignment: .leading, spacing: 14) {
                ChipPicker(options: LockClockFinish.allCases.map { finish in
                    .init(value: finish, title: finish.title, symbol: finish == .glass ? "drop.halffull" : finish == .solid ? "circle.fill" : finish == .gradient ? "rainbow" : finish == .sculpted ? "cube.fill" : "sparkles")
                }, selection: clock.finish)
                switch model.config.lockClock.finish {
                case .glass:
                    Text("The figures are Liquid Glass: your wallpaper shows through them, magnified and frosted.")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                case .solid:
                    swatchRow
                    opacityRow
                case .gradient:
                    ClockGradientControls()
                    opacityRow
                case .vibrant:
                    Text("The colour comes from your wallpaper and glows on it.")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    opacityRow
                case .sculpted:
                    ClockSculptControls()
                    if model.config.lockClock.sculptTwoColors { ClockGradientControls() } else { swatchRow }
                    opacityRow
                }
                if model.config.lockClock.finish != .sculpted {
                    Divider().opacity(0.5)
                    StudioSlider(title: "Soft edges", value: clock.softness, low: "square", high: "circle.dotted",
                                 valueText: model.config.lockClock.softness < 0.02 ? "Crisp" : "\(Int((model.config.lockClock.softness * 100).rounded())) %")
                    StudioToggle(title: "Light and shade",
                                 caption: "Light from above, shade below and a soft glow behind the digits, so they have depth.",
                                 isOn: clock.dimension)
                }
            }
        }
    }

    private var swatchRow: some View {
        HStack(spacing: 7) {
            ForEach(Self.swatches, id: \.self) { hex in
                let color = RGBA(hex: hex)
                let selected = model.config.lockClock.color.hexValue == hex
                Button {
                    withAnimation(.snappy) { model.config.lockClock.color = color }
                } label: {
                    Circle()
                        .fill(color.color)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
                        .padding(3)
                        .overlay(Circle().strokeBorder(selected ? Color.white : Color.clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
            }
            ColorPicker("", selection: Binding(
                get: { model.config.lockClock.color.color },
                set: { model.config.lockClock.color = RGBA(NSColor($0)) }
            ), supportsOpacity: false)
            .labelsHidden()
            .help("Any colour")
        }
    }

    private var opacityRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Opacity").font(.system(size: 13))
                Spacer()
                Text("\(Int((model.config.lockClock.opacity * 100).rounded())) %").font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Image(systemName: "circle.dotted").foregroundStyle(.secondary).frame(width: 20)
                Slider(value: clock.opacity, in: 0.2...1).controlSize(.small)
                Image(systemName: "circle.fill").foregroundStyle(.secondary).frame(width: 20)
            }
        }
    }
}

// MARK: 3D

/// Material, volume and movement of the modelled figures.
private struct ClockSculptControls: View {
    @EnvironmentObject private var model: TactModel
    /// The glass sample shows the wallpaper once it is there.
    @ObservedObject private var backdrop = DesktopBackdrop.shared
    private var clock: Binding<LockClockSettings> { $model.config.lockClock }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(SculptMaterial.allCases) { material in
                    let selected = model.config.lockClock.sculptMaterial == material
                    Button {
                        model.config.lockClock.sculptMaterial = material
                    } label: {
                        VStack(spacing: 4) {
                            if let image = SculptSample.image(model.config.lockClock.numerals.convert("12"), settings: sample(material), size: CGSize(width: 84, height: 46)) {
                                Image(decorative: image, scale: 2)
                            }
                            Text(material.title).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(selected ? 0.12 : 0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? Color.accentColor : Color.white.opacity(0.06), lineWidth: selected ? 2 : 0.6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            StudioSlider(title: "Depth", value: clock.sculptDepth, low: "circle.bottomhalf.filled", high: "circle.fill",
                         valueText: "\(Int((model.config.lockClock.sculptDepth * 100).rounded())) %")
            StudioSlider(title: "Fullness", value: clock.sculptFullness, low: "circle", high: "balloon.fill",
                         valueText: model.config.lockClock.sculptFullness < 0.02 ? "As the font" : "\(Int((model.config.lockClock.sculptFullness * 100).rounded())) %")
            StudioToggle(title: "Turn to the pointer", caption: "Each figure looks a little towards the pointer. A new minute spins in.", isOn: clock.sculptFollows)
            StudioToggle(title: "Two colours", isOn: clock.sculptTwoColors)
        }
    }

    private func sample(_ material: SculptMaterial) -> LockClockSettings {
        var s = model.config.lockClock
        s.sculptMaterial = material
        s.weight = max(s.weight, 0.5)
        return s
    }
}

// MARK: Layout

private struct LayoutSection: View {
    @EnvironmentObject private var model: TactModel
    private var clock: Binding<LockClockSettings> { $model.config.lockClock }

    var body: some View {
        StudioCard(title: "Layout") {
            DividedStack {
                StudioRow(title: "Above the time") {
                    Picker("", selection: clock.date) {
                        ForEach(LockClockDate.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
                StudioRow(title: "Below the time") {
                    Picker("", selection: clock.info) {
                        ForEach(LockClockInfo.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
                StudioRow(title: "Alignment") {
                    ChipPicker(options: LockClockAlignment.allCases.map { .init(value: $0, title: $0 == .leading ? "Left" : $0 == .center ? "Centre" : "Right", symbol: $0.symbol) },
                               selection: clock.alignment)
                }
                StudioRow(title: "Hours") {
                    ChipPicker(options: [
                        .init(value: 0, title: "Like my Mac"),
                        .init(value: 12, title: "12"),
                        .init(value: 24, title: "24")
                    ], selection: Binding(
                        get: { model.config.lockClock.h24.map { $0 ? 24 : 12 } ?? 0 },
                        set: { model.config.lockClock.h24 = $0 == 0 ? nil : ($0 == 24) }
                    ))
                }
                StudioToggle(title: "Leading zero", caption: "09:41 instead of 9:41.", isOn: clock.leadingZero)
                StudioToggle(title: "Subject in front", caption: "Vision finds the subject of your wallpaper and puts it in front of the time, like the Depth Effect.", isOn: clock.depth)
            }
        }
    }
}

// MARK: Texture

/// Living textures inside the digits, each tile showing its own live.
private struct ClockTextureSection: View {
    @EnvironmentObject private var model: TactModel
    private var clock: Binding<LockClockSettings> { $model.config.lockClock }

    var body: some View {
        let settings = model.config.lockClock
        // Figures with a body have a material instead; choosing a texture makes them flat again.
        let current = settings.finish == .sculpted ? ClockTexture.none : settings.texture
        StudioCard(title: "Texture", caption: "Moves inside the digits only. It rests while Tact saves power.") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
                ForEach(ClockTexture.allCases) { texture in
                    TextureTile(texture: texture, selected: current == texture) {
                        if texture != .none, settings.finish == .sculpted { model.config.lockClock.finish = .solid }
                        model.config.lockClock.texture = texture
                    }
                }
            }
            Text(current.blurb)
                .font(.system(size: 11)).foregroundStyle(.secondary)
            if current != .none {
                HStack(spacing: 24) {
                    StudioSlider(title: "Strength", value: clock.textureStrength, low: "circle.lefthalf.filled", high: "circle.fill",
                                 valueText: "\(Int((settings.textureStrength * 100).rounded())) %")
                    StudioSlider(title: "Speed", value: clock.textureSpeed, low: "tortoise", high: "hare",
                                 valueText: "\(Int((settings.textureSpeed * 100).rounded())) %")
                }
                .padding(.top, 4)
            }
        }
    }
}

private struct TextureTile: View {
    let texture: ClockTexture
    let selected: Bool
    let action: () -> Void

    private var sample: some View {
        Text("41")
            .font(.system(size: 34, weight: .bold, design: .rounded))
            .monospacedDigit()
            .fixedSize()
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
                    if texture == .none || texture.isOverlay {
                        sample.foregroundStyle(Color.white.opacity(0.92))
                    }
                    if texture != .none {
                        ClockTextureLayer(texture: texture, speed: 0.45, animated: true)
                            .frame(width: 64, height: 44)
                            .mask { sample.foregroundStyle(Color.white) }
                    }
                }
                .frame(height: 54)
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : Color.white.opacity(0.08), lineWidth: selected ? 2 : 0.6)
                }
                Text(texture.title)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(texture.blurb)
    }
}
