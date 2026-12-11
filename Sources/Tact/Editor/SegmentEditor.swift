import SwiftUI
import AppKit

/// Editor for one segment: a live preview on your wallpaper, then its settings.
struct SegmentEditor: View {
    let surface: Surface

    var body: some View {
        VStack(spacing: 0) {
            PreviewStage(surface: surface)
                .frame(height: 300)
                .clipped()
            Divider()
            Form {
                switch surface {
                case .dock: DockSettingsSection()
                case .desktop: DesktopSettingsSection()
                case .menuBar: MenuBarSettingsSection()
                }
                WidgetListSection(surface: surface)
            }
            .formStyle(.grouped)
        }
    }
}

// MARK: - Preview

struct PreviewStage: View {
    let surface: Surface
    @EnvironmentObject private var model: TactModel

    var body: some View {
        ZStack {
            WallpaperBackdrop(alignment: surface == .menuBar ? .top : (surface == .dock ? .bottom : .center))
                .contentShape(Rectangle())
                .onTapGesture { model.select(nil) }
            switch surface {
            case .dock: DockPreview()
            case .desktop: DesktopPreview()
            case .menuBar: MenuBarPreview()
            }
        }
    }
}

struct WallpaperBackdrop: View {
    var alignment: Alignment = .center
    @EnvironmentObject private var wallpaper: WallpaperProvider

    var body: some View {
        GeometryReader { geo in
            if let image = wallpaper.image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: alignment)
                    .clipped()
            } else {
                LinearGradient(
                    colors: [Color(red: 0.33, green: 0.40, blue: 0.62), Color(red: 0.78, green: 0.56, blue: 0.60)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}

private struct DockPreview: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        if model.config.dock.mode == .bar {
            BarPreview()
        } else {
            shelfPreview
        }
    }

    @ViewBuilder
    private var shelfPreview: some View {
        let shelf = ShelfView(mode: .preview) { widget in model.select(widget.id) }
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if model.widgets(on: .dock).isEmpty {
                Text("Add a widget below to fill the shelf.")
                    .font(.callout)
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.4), radius: 3)
                    .padding(.bottom, 12)
                FakeDock(iconSize: 40)
            } else {
                switch model.config.dock.placement {
                case .besideDockLeft:
                    HStack(alignment: .bottom, spacing: -10) { shelf; FakeDock(iconSize: 40) }
                case .aboveDock:
                    VStack(spacing: -24) { shelf; FakeDock(iconSize: 40) }
                case .bottomLeft:
                    HStack(alignment: .bottom) { shelf; Spacer(); FakeDock(iconSize: 40); Spacer() }
                case .besideDockRight, .bottomRight, .custom:
                    HStack(alignment: .bottom, spacing: -10) { FakeDock(iconSize: 40); shelf }
                }
            }
        }
        .padding(.horizontal, 12)
    }
}

/// The Tact Dock on the wallpaper, scaled down to fit the preview.
private struct BarPreview: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var apps: DockAppsService

    var body: some View {
        GeometryReader { geo in
            let size = BarLayout.make(model: model, apps: apps, fitting: nil, icon: 40).metrics.panelSize
            let scale = min(1, (geo.size.width - 8) / size.width)
            DockBarView(mode: .preview, previewIcon: 40)
                .fixedSize()
                .scaleEffect(scale, anchor: .bottom)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
    }
}

struct FakeDock: View {
    var iconSize: CGFloat

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(PreviewIcons.dockApps.enumerated()), id: \.offset) { item in
                Image(nsImage: item.element)
                    .resizable()
                    .frame(width: iconSize, height: iconSize)
            }
        }
        .padding(6)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
        }
        .padding(Layout.panelMargin)
        .allowsHitTesting(false)
    }
}

private struct DesktopPreview: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        let widgets = model.widgets(on: .desktop)
        if widgets.isEmpty {
            Text("Add a widget below to place it on your desktop.")
                .font(.callout)
                .foregroundStyle(Color.white)
                .shadow(color: Color.black.opacity(0.4), radius: 3)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(widgets) { widget in
                        WidgetView(widget: widget, form: .desktop)
                            .overlay {
                                if model.selectedWidgetID == widget.id {
                                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                                        .strokeBorder(Color.accentColor, lineWidth: 3)
                                        .padding(-5)
                                }
                            }
                            .onTapGesture { model.select(widget.id) }
                    }
                }
                .padding(28)
            }
        }
    }
}

private struct MenuBarPreview: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        VStack(spacing: 0) {
            FakeMenuBar()
            Spacer()
            VStack(spacing: 6) {
                Image(systemName: "cursorarrow.click")
                    .font(.system(size: 22))
                Text(model.widgets(on: .menuBar).isEmpty
                     ? "Add a widget below to show it in the menu bar."
                     : "Select an item to style it. Click it in your real menu bar to open its panel.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.white)
            .shadow(color: Color.black.opacity(0.45), radius: 3)
            .padding(.horizontal, 40)
            Spacer()
        }
    }
}

private struct FakeMenuBar: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 14) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 13, weight: .semibold))
                Text("Finder").font(.system(size: 13, weight: .bold))
                ForEach(["File", "Edit", "View", "Go", "Window"], id: \.self) { title in
                    Text(title).font(.system(size: 13))
                }
                Spacer(minLength: 8)
                ForEach(model.widgets(on: .menuBar)) { widget in
                    MenuBarPreviewItem(widget: widget, now: context.date)
                }
                if model.config.menuBar.showsTactIcon {
                    Image(nsImage: TactGlyph.image(size: 16))
                        .renderingMode(.template)
                }
                Image(systemName: "wifi")
                Image(systemName: "switch.2")
                Text("\(Fmt.shortWeekday(context.date)) \(Fmt.time(context.date))")
                    .font(.system(size: 13))
            }
            .font(.system(size: 13))
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(.ultraThinMaterial)
        }
    }
}

private struct MenuBarPreviewItem: View {
    let widget: WidgetInstance
    let now: Date
    @EnvironmentObject private var model: TactModel

    var body: some View {
        let settings = model.config.menuBar
        let style = model.style(for: .menuBar)
        let text = CompactText.text(for: widget, maxLength: settings.maxLength, now: now)
        HStack(spacing: 4) {
            if settings.showsIcons || text.isEmpty {
                Image(systemName: CompactText.symbol(for: widget))
            }
            if !text.isEmpty {
                Text(text)
                    .font(settings.useStyleFont ? style.font(13) : Font.system(size: 13))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(model.selectedWidgetID == widget.id ? Color.accentColor.opacity(0.35) : Color.clear)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.select(widget.id) }
        .opacity(widget.isEnabled ? 1 : 0.4)
    }
}

// MARK: - Settings sections

private struct DockSettingsSection: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Section {
            Picker("Style", selection: $model.config.dock.mode) {
                ForEach(DockMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        } footer: {
            Text(model.config.dock.mode == .bar
                 ? "Your apps, widgets and the Trash in one Dock. The apps come from the system Dock."
                 : "A shelf with widget tiles next to the system Dock.")
                .foregroundStyle(.secondary)
        }
        if model.config.dock.mode == .bar {
            BarSettings()
        } else {
            ShelfSettings()
        }
    }
}

private struct BarSettings: View {
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var guardian = WindowGuard.shared

    var body: some View {
        Section {
            Toggle("Show the Tact Dock", isOn: $model.config.dock.isEnabled)
            LabeledContent("Icon size") {
                HStack {
                    Slider(value: $model.config.dock.barIconSize, in: 32...96, step: 1)
                    Text("\(Int(model.config.dock.barIconSize)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            Toggle("Magnify on hover", isOn: $model.config.dock.magnify)
            Toggle("Show open apps that aren't in the Dock", isOn: $model.config.dock.barShowsRunningApps)
            Toggle("Show the Trash", isOn: $model.config.dock.barShowsTrash)
            Toggle("Hide until the pointer reaches the bottom edge", isOn: $model.config.dock.autoHide)
            Toggle("Keep above windows", isOn: $model.config.dock.keepAboveWindows)
        } header: {
            Text("Tact Dock")
        } footer: {
            Text("Click an app to open it, right-click for more. Click a widget to open it. If the Dock is wider than the screen, the icons get smaller.")
                .foregroundStyle(.secondary)
        }
        Section {
            Toggle("Keep windows above the Tact Dock", isOn: $model.config.dock.keepWindowsClear)
            if model.config.dock.keepWindowsClear && !guardian.isTrusted {
                LabeledContent("Needs Accessibility access") {
                    Button("Open Settings") {
                        guardian.requestPermission(force: true)
                        guardian.openAccessibilitySettings()
                    }
                }
            }
        } footer: {
            Text("Maximized and snapped windows (⌘0, BetterSnapTool, Divvy, macOS tiling) end just above the bar instead of going under it.")
                .foregroundStyle(.secondary)
        }
        Section {
            Toggle("Hide the system Dock", isOn: $model.config.dock.hideSystemDock)
        } footer: {
            Text("Turns on the system Dock's auto-hide with a long delay, so only the Tact Dock is visible. Your own Dock settings are kept and come back when you turn this off or quit Tact. The Dock restarts briefly each time.")
                .foregroundStyle(.secondary)
        }
    }
}

private struct ShelfSettings: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Section {
            Toggle("Show the Tact shelf", isOn: $model.config.dock.isEnabled)
            Picker("Placement", selection: $model.config.dock.placement) {
                ForEach(ShelfPlacement.allCases) { placement in
                    Text(placement.title).tag(placement)
                }
            }
            Toggle("Match Dock icon size", isOn: Binding(
                get: { model.config.dock.tileSize == 0 },
                set: { match in model.config.dock.tileSize = match ? 0 : Double(DockGeometry.matchingTileSide()) }
            ))
            if model.config.dock.tileSize > 0 {
                LabeledContent("Tile size") {
                    HStack {
                        Slider(value: $model.config.dock.tileSize, in: 36...96, step: 1)
                        Text("\(Int(model.config.dock.tileSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            Group {
                LabeledContent("Spacing") {
                    Slider(value: $model.config.dock.spacing, in: 2...20, step: 1)
                }
                LabeledContent("Horizontal offset") {
                    Slider(value: $model.config.dock.offsetX, in: -400...400, step: 1)
                }
                LabeledContent("Vertical offset") {
                    Slider(value: $model.config.dock.offsetY, in: -20...240, step: 1)
                }
            }
            Group {
                Toggle("Magnify on hover", isOn: $model.config.dock.magnify)
                Toggle("Hide until the pointer reaches the bottom edge", isOn: $model.config.dock.autoHide)
                Toggle("Keep above windows", isOn: $model.config.dock.keepAboveWindows)
                Toggle("Show the cover in Tact's Dock icon", isOn: $model.config.dock.coverInDockIcon)
            }
        } header: {
            Text("Shelf")
        } footer: {
            Text("Click a tile to open it, hover for controls. Hold ⌥ and drag the shelf to put it anywhere.")
                .foregroundStyle(.secondary)
        }
    }
}

private struct DesktopSettingsSection: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Section {
            Toggle("Show desktop widgets", isOn: $model.config.desktop.isEnabled)
            Toggle("Snap to edges and other widgets", isOn: $model.config.desktop.snapToNeighbors)
            Toggle("Lock positions", isOn: $model.config.desktop.lockPositions)
            LabeledContent("Layout") {
                Button("Arrange automatically") { model.resetDesktopLayout() }
            }
        } header: {
            Text("Desktop")
        } footer: {
            Text("Widgets sit on the desktop behind your windows. Hold ⌥ and drag one to move it.")
                .foregroundStyle(.secondary)
        }
    }
}

private struct MenuBarSettingsSection: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Section {
            Toggle("Show menu bar widgets", isOn: $model.config.menuBar.isEnabled)
            Toggle("Show the Tact icon", isOn: $model.config.menuBar.showsTactIcon)
            Toggle("Show symbols", isOn: $model.config.menuBar.showsIcons)
            Toggle("Use the Tact font in the menu bar", isOn: $model.config.menuBar.useStyleFont)
            LabeledContent("Text length") {
                HStack {
                    Slider(
                        value: Binding(
                            get: { Double(model.config.menuBar.maxLength) },
                            set: { model.config.menuBar.maxLength = Int($0) }
                        ),
                        in: 8...60,
                        step: 1
                    )
                    Text("\(model.config.menuBar.maxLength)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .trailing)
                }
            }
        } header: {
            Text("Menu bar")
        } footer: {
            Text("Each widget gets its own item. Click it to open a panel with the full widget.")
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Widget list

private struct WidgetListSection: View {
    let surface: Surface
    @EnvironmentObject private var model: TactModel

    var body: some View {
        let widgets = model.widgets(on: surface, includeDisabled: true)
        Section {
            if widgets.isEmpty {
                Text("No widgets yet.")
                    .foregroundStyle(.secondary)
            }
            ForEach(widgets) { widget in
                WidgetRow(widget: widget, surface: surface)
            }
        } header: {
            HStack {
                Text("Widgets in \(model.activeScene.name)")
                Spacer()
                AddWidgetMenu(surface: surface)
            }
        }
    }
}

private struct WidgetRow: View {
    let widget: WidgetInstance
    let surface: Surface
    @EnvironmentObject private var model: TactModel

    private var selected: Bool { model.selectedWidgetID == widget.id }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: widget.kind.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(widget.kind.title)
                if !widget.style.isEmpty {
                    Text(widget.style.setCount == 1 ? "1 style change" : "\(widget.style.setCount) style changes")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if surface != .menuBar {
                Picker("Size", selection: Binding(
                    get: { widget.size },
                    set: { value in model.updateWidget(widget.id) { $0.size = value } }
                )) {
                    ForEach(WidgetSize.allCases) { size in
                        Text(size.title(on: surface)).tag(size)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 150)
            }
            Toggle("Visible", isOn: Binding(
                get: { widget.isEnabled },
                set: { value in model.updateWidget(widget.id) { $0.isEnabled = value } }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            Menu {
                Button(surface == .desktop ? "Move Earlier" : "Move Left") { model.moveWidget(widget.id, by: -1) }
                Button(surface == .desktop ? "Move Later" : "Move Right") { model.moveWidget(widget.id, by: 1) }
                Divider()
                Button("Edit Style") { model.select(widget.id) }
                Button("Remove", role: .destructive) { model.removeWidget(widget.id) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.vertical, 2)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.14) : Color.clear)
                .padding(.horizontal, -8)
                .padding(.vertical, -3)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.select(widget.id) }
    }
}

private struct AddWidgetMenu: View {
    let surface: Surface
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Menu {
            ForEach(WidgetKind.allCases) { kind in
                Button {
                    model.addWidget(kind, to: surface)
                } label: {
                    Label(kind.title, systemImage: kind.symbol)
                }
            }
        } label: {
            Label("Add Widget", systemImage: "plus")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}
