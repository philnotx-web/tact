import SwiftUI
import AppKit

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
        .environment(\.tactPreview, true)
    }
}

struct WallpaperBackdrop: View {
    var alignment: Alignment = .center
    @EnvironmentObject private var wallpaper: WallpaperProvider

    var body: some View {
        GeometryReader { geo in
            if let image = wallpaper.image {
                Image(nsImage: image)
                    .fillsFrame()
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
                        let size = widget.desktopSize
                        let fit = min(1, 190 / size.height)
                        WidgetView(widget: widget, form: .desktop)
                            .scaleEffect(fit, anchor: .topLeading)
                            .frame(width: size.width * fit, height: size.height * fit, alignment: .topLeading)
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

struct FakeMenuBar: View {
    /// Larger than life for the welcome tour: only the right end, the first item clicked open.
    var closeUp = false
    @EnvironmentObject private var model: TactModel

    private var scale: CGFloat { closeUp ? 1.6 : 1 }

    var body: some View {
        let widgets = model.widgets(on: .menuBar)
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 14 * scale) {
                if !closeUp {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Finder").font(.system(size: 13, weight: .bold))
                    ForEach(["File", "Edit", "View", "Go", "Window"], id: \.self) { title in
                        Text(title).font(.system(size: 13))
                    }
                }
                Spacer(minLength: 8)
                ForEach(widgets) { widget in
                    MenuBarPreviewItem(widget: widget, now: context.date, scale: scale, opensCard: closeUp && widget.id == widgets.first?.id)
                }
                if model.config.menuBar.showsTactIcon {
                    Image(nsImage: TactGlyph.image(size: 16 * scale))
                        .renderingMode(.template)
                }
                Image(systemName: "wifi")
                Image(systemName: "switch.2")
                Text("\(Fmt.shortWeekday(context.date)) \(Fmt.time(context.date))")
            }
            .font(.system(size: 13 * scale))
            .padding(.horizontal, 14 * scale)
            .frame(height: 28 * scale)
            .background(.ultraThinMaterial)
        }
    }
}

private struct MenuBarPreviewItem: View {
    let widget: WidgetInstance
    let now: Date
    var scale: CGFloat = 1
    /// Its card hangs below it, as after a click.
    var opensCard = false
    @EnvironmentObject private var model: TactModel

    var body: some View {
        let settings = model.config.menuBar
        let style = model.style(for: .menuBar)
        let text = CompactText.text(for: widget, maxLength: scale > 1 ? min(settings.maxLength, 18) : settings.maxLength, now: now)
        HStack(spacing: 4 * scale) {
            if settings.showsIcons || text.isEmpty {
                Image(systemName: CompactText.symbol(for: widget))
            }
            if !text.isEmpty {
                Text(text)
                    .font(settings.useStyleFont ? style.font(13 * scale) : Font.system(size: 13 * scale))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 6 * scale)
        .padding(.vertical, 2 * scale)
        .background {
            RoundedRectangle(cornerRadius: 5 * scale, style: .continuous)
                .fill(opensCard ? Color.primary.opacity(0.16) : (model.selectedWidgetID == widget.id ? Color.accentColor.opacity(0.35) : Color.clear))
        }
        .overlay(alignment: .top) {
            if opensCard {
                CardContent(widgetID: widget.id)
                    .fixedSize()
                    .scaleEffect(0.48, anchor: .top)
                    .offset(y: 26 * scale - Layout.cardMargin * 0.48 + 10)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.select(widget.id) }
        .opacity(widget.isEnabled ? 1 : 0.4)
    }
}

