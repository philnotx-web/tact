import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// The pages of the Tact window.
enum StudioPage: String, CaseIterable, Identifiable {
    case dock, desktop, menuBar, look, wallpaper, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dock: return "Dock"
        case .desktop: return "Desktop"
        case .menuBar: return "Menu Bar"
        case .look: return "Look"
        case .wallpaper: return "Wallpaper"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .dock: return "dock.rectangle"
        case .desktop: return "square.grid.2x2"
        case .menuBar: return "menubar.rectangle"
        case .look: return "paintpalette"
        case .wallpaper: return "photo.on.rectangle"
        case .settings: return "gearshape"
        }
    }

    var subtitle: String {
        switch self {
        case .dock: return "Your apps and widgets at the bottom of the screen."
        case .desktop: return "Widgets that sit on your desktop, behind your windows."
        case .menuBar: return "Small live items next to the clock."
        case .look: return "One look for everything, or a different one per place."
        case .wallpaper: return "Change your desktop picture without leaving Tact."
        case .settings: return "Scenes, fonts, haptics, shortcuts and more."
        }
    }

    var surface: Surface? {
        switch self {
        case .dock: return .dock
        case .desktop: return .desktop
        case .menuBar: return .menuBar
        default: return nil
        }
    }
}

/// Shared state of the Tact window.
@MainActor
final class StudioState: ObservableObject {
    static let shared = StudioState()
    @Published var page: StudioPage = .dock
    /// Which level the Look page edits.
    @Published var lookScope: StyleScope = .global
    private init() {}

    func editLook(of widget: WidgetInstance) {
        lookScope = .widget(widget.id)
        page = .look
    }
}

// MARK: - Window content

struct StudioView: View {
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var state = StudioState.shared
    @ObservedObject private var onboarding = OnboardingState.shared

    var body: some View {
        HStack(spacing: 0) {
            StudioRail()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.page.title)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                        Text(state.page.subtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 4)
                    page
                }
                .padding(.horizontal, 34)
                .padding(.top, 38)
                .padding(.bottom, 40)
                .frame(maxWidth: 1000, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            .id(state.page)
        }
        .background(StudioBackdrop())
        .overlay {
            if onboarding.isShown { OnboardingView().transition(.opacity) }
        }
        .environment(\.colorScheme, .dark)
        .tint(Color(red: 0.55, green: 0.62, blue: 1))
        .onChange(of: state.page) { _, page in
            if let surface = page.surface { model.route = .segment(surface) }
            model.select(nil)
        }
    }

    @ViewBuilder
    private var page: some View {
        switch state.page {
        case .dock: DockPage()
        case .desktop: DesktopPage()
        case .menuBar: MenuBarPage()
        case .look: LookPage()
        case .wallpaper: WallpaperPage()
        case .settings: SettingsPage()
        }
    }
}

/// Your wallpaper, blurred and darkened, behind the whole window.
private struct StudioBackdrop: View {
    @EnvironmentObject private var wallpaper: WallpaperProvider

    var body: some View {
        ZStack {
            Color(red: 0.07, green: 0.07, blue: 0.09)
            if let image = wallpaper.blurred ?? wallpaper.image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .saturation(1.25)
                    .opacity(0.6)
            }
            LinearGradient(
                colors: [Color.black.opacity(0.25), Color.black.opacity(0.6)],
                startPoint: .top, endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Rail

private struct StudioRail: View {
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var state = StudioState.shared
    @State private var showsScenes = false

    var body: some View {
        VStack(spacing: 6) {
            Text("tact")
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.top, 44)
                .padding(.bottom, 14)
            ForEach(StudioPage.allCases) { page in
                RailButton(page: page, selected: state.page == page) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { state.page = page }
                }
                if page == .menuBar {
                    Rectangle().fill(.white.opacity(0.1)).frame(width: 28, height: 1).padding(.vertical, 6)
                }
            }
            Spacer()
            Button { showsScenes.toggle() } label: {
                VStack(spacing: 3) {
                    Image(systemName: model.activeScene.symbol)
                        .font(.system(size: 15, weight: .medium))
                    Text(model.activeScene.name)
                        .font(.system(size: 9, weight: .medium))
                        .lineLimit(1)
                }
                .frame(width: 56, height: 46)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Scene")
            .popover(isPresented: $showsScenes, arrowEdge: .trailing) { ScenePopover() }
            Button {
                model.isHidden.toggle()
                Haptics.play(model.config.general.hapticSurface)
            } label: {
                Image(systemName: model.isHidden ? "eye.slash" : "eye")
                    .font(.system(size: 13))
                    .frame(width: 56, height: 30)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(model.isHidden ? "Show Tact (⌃⌥⌘T)" : "Hide Tact for a moment (⌃⌥⌘T)")
            .padding(.bottom, 14)
        }
        .frame(width: 76)
        .background(Color.black.opacity(0.28))
        .overlay(alignment: .trailing) {
            Rectangle().fill(.white.opacity(0.06)).frame(width: 1)
        }
    }
}

private struct RailButton: View {
    let page: StudioPage
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: page.symbol)
                    .font(.system(size: 17, weight: selected ? .semibold : .regular))
                    .frame(width: 44, height: 34)
                    .background {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(selected ? Color.white.opacity(0.16) : (hovering ? Color.white.opacity(0.07) : .clear))
                    }
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        }
                    }
                Text(page.title)
                    .font(.system(size: 9.5, weight: selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.6))
            .frame(width: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct ScenePopover: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Scenes").font(.headline).padding(.bottom, 4)
            ForEach(model.config.scenes) { scene in
                Button { model.activateScene(scene.id) } label: {
                    HStack {
                        Image(systemName: scene.symbol).frame(width: 20)
                        Text(scene.name)
                        Spacer()
                        if scene.id == model.config.activeSceneID { Image(systemName: "checkmark") }
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 8)
                    .background(RoundedRectangle(cornerRadius: 7).fill(scene.id == model.config.activeSceneID ? Color.white.opacity(0.1) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Divider().padding(.vertical, 4)
            Button("New Scene") { model.addScene() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            Text("A scene remembers which widgets are where. ⌃⌥⌘S switches.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(width: 240)
    }
}

// MARK: - Building blocks

/// A rounded panel that groups a few related settings.
struct StudioCard<Content: View>: View {
    var title: String?
    var caption: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if title != nil || caption != nil {
                VStack(alignment: .leading, spacing: 2) {
                    if let title {
                        Text(title).font(.system(size: 14, weight: .semibold))
                    }
                    if let caption {
                        Text(caption).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.06))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
        }
    }
}

/// A row of pill buttons. One is selected.
struct ChipPicker<Value: Hashable>: View {
    struct Option: Identifiable {
        var id: String { title }
        var value: Value
        var title: String
        var symbol: String? = nil
    }

    let options: [Option]
    @Binding var selection: Value

    var body: some View {
        FlowRow(spacing: 8) {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { selection = option.value }
                } label: {
                    HStack(spacing: 6) {
                        if let symbol = option.symbol {
                            Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                        }
                        Text(option.title).font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .foregroundStyle(selected ? Color.black : Color.white.opacity(0.85))
                    .background(Capsule().fill(selected ? Color.white : Color.white.opacity(0.08)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(selected ? 0 : 0.1), lineWidth: 0.5))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Lays out children left to right and wraps to the next line.
struct FlowRow: SwiftUI.Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, width: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += row + spacing
                x = 0
                row = 0
            }
            x += size.width + spacing
            row = max(row, size.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += row + spacing
                x = bounds.minX
                row = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// A switch with a title and a one-line explanation.
struct StudioToggle: View {
    let title: String
    var caption: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let caption {
                    Text(caption).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

/// A big selectable tile with an icon, used for either/or choices.
struct ChoiceTile: View {
    let title: String
    let caption: String
    let symbol: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(selected ? 0.2 : 0.07)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13.5, weight: .semibold))
                    Text(caption).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.3))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.12 : 0.04))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(selected ? 0.35 : 0.08), lineWidth: selected ? 1 : 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The live preview of a place, on your wallpaper.
private struct Stage: View {
    let surface: Surface
    var height: CGFloat = 230

    var body: some View {
        PreviewStage(surface: surface)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }
}

// MARK: - Arranging the Tact Dock

/// The Tact Dock on your wallpaper, the way it looks on screen. Apps, widgets and
/// Downloads are dragged into place right here, and the real Dock follows at once.
/// A click on a widget brings its options into the bar below.
private struct DockArranger: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var apps: DockAppsService
    @State private var showsGallery = false
    @State private var showsOptions = false

    private let icon: CGFloat = 46

    private var selected: WidgetInstance? {
        model.widget(id: model.selectedWidgetID).flatMap { $0.surface == .dock ? $0 : nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            stage
            toolbar
            hiddenWidgets
        }
    }

    private var stage: some View {
        ZStack {
            WallpaperBackdrop(alignment: .bottom)
                .contentShape(Rectangle())
                .onTapGesture { model.select(nil) }
            GeometryReader { geo in
                let size = BarLayout.make(model: model, apps: apps, fitting: nil, icon: icon).metrics.panelSize
                let scale = min(1, (geo.size.width - 8) / size.width)
                DockBarView(mode: .preview, previewIcon: icon, previewScale: scale)
                    .fixedSize()
                    .scaleEffect(scale, anchor: .bottom)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
            }
        }
        .environment(\.tactPreview, true)
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button { showsGallery.toggle() } label: {
                Label("Add Widget", systemImage: "plus")
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().strokeBorder(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showsGallery, arrowEdge: .bottom) {
                WidgetGallery(surface: .dock) { showsGallery = false }
            }

            if let widget = selected {
                Rectangle().fill(Color.white.opacity(0.15)).frame(width: 1, height: 18)
                Label(widget.kind.title, systemImage: widget.kind.symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                Button(widget.size == .small ? "Make Wide" : "Make Square") {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        model.updateWidget(widget.id) { $0.size = $0.size == .small ? .medium : .small }
                    }
                }
                Button("Options…") { showsOptions = true }
                    .popover(isPresented: $showsOptions, arrowEdge: .bottom) {
                        Form { WidgetOptionsSection(widget: widget) }
                            .formStyle(.grouped)
                            .frame(width: 340, height: 380)
                            .withTactEnvironment()
                    }
                Button("Look…") { StudioState.shared.editLook(of: widget) }
                Button("Hide") {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        model.updateWidget(widget.id) { $0.isEnabled = false }
                    }
                    model.select(nil)
                }
                Button("Remove", role: .destructive) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { model.removeWidget(widget.id) }
                }
            } else {
                Text("Drag apps, widgets and Downloads to move them. Click a widget for its options.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
    }

    @ViewBuilder
    private var hiddenWidgets: some View {
        let hidden = model.widgets(on: .dock, includeDisabled: true).filter { !$0.isEnabled }
        if !hidden.isEmpty {
            HStack(spacing: 8) {
                Text("Hidden")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                ForEach(hidden) { widget in
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                            model.updateWidget(widget.id) { $0.isEnabled = true }
                        }
                    } label: {
                        Label("Show \(widget.kind.title)", systemImage: widget.kind.symbol)
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .controlSize(.small)
                }
            }
        }
    }
}

// MARK: - Widgets in a place

/// The widgets of one place as chips: size, visibility, options, order.
private struct WidgetStrip: View {
    let surface: Surface
    @EnvironmentObject private var model: TactModel
    @State private var showsGallery = false

    var body: some View {
        let widgets = model.widgets(on: surface, includeDisabled: true)
        StudioCard(title: "Widgets here", caption: widgets.isEmpty ? "Nothing yet. Add one from the gallery." : "Click a widget for its options. Drag one onto another to change the order.") {
            FlowRow(spacing: 10) {
                ForEach(widgets) { widget in
                    WidgetChip(widget: widget, surface: surface)
                }
                Button { showsGallery.toggle() } label: {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().strokeBorder(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showsGallery, arrowEdge: .bottom) {
                    WidgetGallery(surface: surface) { showsGallery = false }
                }
            }
        }
    }
}

private struct WidgetChip: View {
    let widget: WidgetInstance
    let surface: Surface
    @EnvironmentObject private var model: TactModel
    @State private var showsOptions = false
    @State private var dropTargeted = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: widget.kind.symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.white.opacity(0.12)))
            Text(widget.kind.title)
                .font(.system(size: 12.5, weight: .medium))
            if surface != .menuBar {
                Button {
                    model.updateWidget(widget.id) { $0.size = $0.size == .small ? .medium : .small }
                } label: {
                    Text(widget.size.title(on: surface))
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .help("Switch size")
            }
            Menu {
                Button(widget.isEnabled ? "Hide" : "Show") { model.updateWidget(widget.id) { $0.isEnabled.toggle() } }
                Button("Options…") { showsOptions = true }
                Button("Change Look…") { StudioState.shared.editLook(of: widget) }
                Divider()
                Button(surface == .desktop ? "Move Earlier" : "Move Left") { model.moveWidget(widget.id, by: -1) }
                Button(surface == .desktop ? "Move Later" : "Move Right") { model.moveWidget(widget.id, by: 1) }
                Divider()
                Button("Remove", role: .destructive) { model.removeWidget(widget.id) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 20, height: 20)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(model.selectedWidgetID == widget.id ? 0.16 : 0.08)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
        .opacity(widget.isEnabled ? 1 : 0.45)
        .contentShape(Capsule())
        .onTapGesture {
            model.select(widget.id)
            showsOptions = true
        }
        // Drag a chip onto another one to change the order.
        .draggable(widget.id.uuidString) {
            Label(widget.kind.title, systemImage: widget.kind.symbol)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(.regularMaterial))
        }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let id = UUID(uuidString: raw), id != widget.id,
                  model.widget(id: id)?.surface == surface else { return false }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { model.moveWidget(id, onto: widget.id) }
            return true
        } isTargeted: { targeted in
            dropTargeted = targeted
        }
        .overlay {
            if dropTargeted {
                Capsule().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5)
            }
        }
        .popover(isPresented: $showsOptions, arrowEdge: .bottom) {
            Form { WidgetOptionsSection(widget: widget) }
                .formStyle(.grouped)
                .frame(width: 340, height: 380)
                .withTactEnvironment()
        }
    }
}

/// Every widget, to add one to a place.
private struct WidgetGallery: View {
    let surface: Surface
    let done: () -> Void
    @EnvironmentObject private var model: TactModel

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(WidgetKind.allCases) { kind in
                    Button {
                        model.addWidget(kind, to: surface)
                        done()
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: kind.symbol)
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 32, height: 32)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.accentColor.opacity(0.25)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(kind.title).font(.system(size: 12.5, weight: .semibold))
                                Text(kind.blurb).font(.system(size: 11)).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .frame(width: 460, height: 420)
    }
}

// MARK: - Dock

private struct DockPage: View {
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var guardian = WindowGuard.shared
    @ObservedObject private var hotKeys = HotKeyCenter.shared

    private var snapKeysTaken: Bool {
        !hotKeys.taken.isDisjoint(with: Set(HotKeyAction.allCases.filter(\.isSnap))) || !hotKeys.snapConflicts.isEmpty
    }

    var body: some View {
        let dock = $model.config.dock
        // The Tact Dock is arranged right here, on a copy of itself.
        if model.config.dock.mode == .bar {
            DockArranger()
            DockPresetsCard()
        } else {
            Stage(surface: .dock)
        }

        StudioCard(title: "Style") {
            HStack(spacing: 12) {
                ChoiceTile(title: "Tact Dock", caption: "Your apps, widgets and the Trash in one bar. Replaces the macOS Dock.",
                           symbol: "dock.rectangle", selected: model.config.dock.mode == .bar) { dock.mode.wrappedValue = .bar }
                ChoiceTile(title: "Shelf", caption: "Widget tiles next to the macOS Dock.",
                           symbol: "rectangle.split.3x1", selected: model.config.dock.mode == .shelf) { dock.mode.wrappedValue = .shelf }
            }
        }

        if model.config.dock.mode == .bar {
            BarSizeCard()
            BarScreenCard()
            StudioCard(title: "Appear", caption: "How the Dock comes in: after full screen, with auto-hide and at launch.") {
                HStack(alignment: .center) {
                    ChipPicker(options: BarAnimation.allCases.map { .init(value: $0, title: $0.title, symbol: $0.symbol) },
                               selection: dock.barAnimation)
                    Spacer()
                    Button("Try It") {
                        NotificationCenter.default.post(name: BarController.previewAnimation, object: nil)
                    }
                    .controlSize(.small)
                }
            }
            StudioCard(title: "Quit", caption: "How an app's icon leaves the Dock when you quit it.") {
                ChipPicker(options: QuitAnimation.allCases.map { .init(value: $0, title: $0.title, symbol: $0.symbol) },
                           selection: dock.quitAnimation)
            }
            StudioCard(title: "Behavior") {
                VStack(spacing: 14) {
                    StudioToggle(title: "Keep windows above the Dock",
                                 caption: "Maximized and snapped windows (⌘0, BetterSnapTool, Divvy) end just above the bar.",
                                 isOn: dock.keepWindowsClear)
                    if model.config.dock.keepWindowsClear && !guardian.isTrusted {
                        PermissionNote(text: "Tact needs Accessibility access for this.") {
                            guardian.requestPermission(force: true)
                            guardian.openAccessibilitySettings()
                        }
                    }
                    StudioToggle(title: "Place windows with ⌘0, ⌘1, ⌘2, ⌘5–⌘8",
                                 caption: "Full screen, halves and quarters – already above the Dock, in one step. Press again to undo.",
                                 isOn: dock.snapShortcuts)
                    StudioToggle(title: "Snap windows dragged to an edge",
                                 caption: "Drag a window to the left or right edge, the top or a corner. An outline shows where it lands.",
                                 isOn: dock.edgeSnapping)
                    if snapKeysTaken {
                        PermissionNote(text: "\(hotKeys.snapConflicts.joined(separator: ", ")) also move windows, so they move twice. Quit them or turn their snapping off.") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                    StudioToggle(title: "Hide the macOS Dock", caption: "Comes back when you turn this off or quit Tact.", isOn: dock.hideSystemDock)
                    StudioToggle(title: "Magnify on hover", isOn: dock.magnify)
                    StudioToggle(title: "Hide until the pointer reaches the bottom", isOn: dock.autoHide)
                    StudioToggle(title: "Show open apps that aren't pinned", isOn: dock.barShowsRunningApps)
                    StudioToggle(title: "Show the Trash", isOn: dock.barShowsTrash)
                    StudioToggle(title: "Show Downloads", caption: "A stack with your newest downloads, before the Trash.", isOn: dock.barShowsDownloads)
                    if model.config.dock.pinnedApps != nil {
                        HStack {
                            Text("Your own app list is in use. Drag icons to sort them, right-click to keep or remove.")
                                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                            Spacer()
                            Button("Use the macOS Dock's Apps") { DockAppsService.shared.followMacOSDock() }.controlSize(.small)
                        }
                    }
                }
            }
        } else {
            StudioCard(title: "Where") {
                ChipPicker(options: ShelfPlacement.allCases.map { .init(value: $0, title: $0.title) }, selection: dock.placement)
            }
            StudioCard(title: "Behavior") {
                VStack(spacing: 14) {
                    StudioToggle(title: "Match the macOS Dock icon size", isOn: Binding(
                        get: { model.config.dock.tileSize == 0 },
                        set: { match in dock.tileSize.wrappedValue = match ? 0 : Double(DockGeometry.matchingTileSide()) }
                    ))
                    StudioToggle(title: "Magnify on hover", isOn: dock.magnify)
                    StudioToggle(title: "Hide until the pointer reaches the bottom", isOn: dock.autoHide)
                    StudioToggle(title: "Show the cover in Tact's Dock icon", isOn: dock.coverInDockIcon)
                }
            }
        }
        if model.config.dock.mode != .bar {
            WidgetStrip(surface: .dock)
        }
    }
}

private struct PermissionNote: View {
    let text: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield").foregroundStyle(.orange)
            Text(text).font(.system(size: 12))
            Spacer()
            Button("Allow…", action: action).controlSize(.small)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.12)))
    }
}

// MARK: - Desktop

private struct DesktopPage: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Stage(surface: .desktop)
        WidgetStrip(surface: .desktop)
        StudioCard(title: "Behavior", caption: "Drag a widget on your desktop to move it. Over a note's text, hold ⌥.") {
            VStack(spacing: 14) {
                StudioToggle(title: "Show desktop widgets", isOn: $model.config.desktop.isEnabled)
                StudioToggle(title: "Snap to edges and other widgets", isOn: $model.config.desktop.snapToNeighbors)
                StudioToggle(title: "Lock positions", isOn: $model.config.desktop.lockPositions)
                HStack {
                    Spacer()
                    Button("Arrange Automatically") { model.resetDesktopLayout() }
                }
            }
        }
        CatCard()
    }
}

/// The pixel cat: on or off, which coat, how big, and whether it talks.
private struct CatCard: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        StudioCard(title: "Pixel Cat", caption: "A cat that lives on top of your Dock. Click to pet it, drag to pick it up.") {
            VStack(alignment: .leading, spacing: 14) {
                StudioToggle(title: "Show the cat", isOn: $model.config.gadgets.cat)
                HStack(spacing: 10) {
                    ForEach(CatCoat.allCases) { coat in
                        let selected = model.config.gadgets.catCoat == coat
                        Button {
                            model.config.gadgets.catCoat = coat
                            if !model.config.gadgets.cat { model.config.gadgets.cat = true }
                        } label: {
                            VStack(spacing: 6) {
                                if let image = CatArt.image(.sit, coat: coat) {
                                    Image(decorative: image, scale: 1)
                                        .interpolation(.none)
                                        .resizable()
                                        .frame(width: 28 * 2, height: 20 * 2)
                                }
                                Text(coat.title)
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                            }
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.primary.opacity(selected ? 0.12 : 0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                ChipPicker(options: [
                    .init(value: 2, title: "Small"),
                    .init(value: 3, title: "Medium"),
                    .init(value: 4, title: "Large")
                ], selection: $model.config.gadgets.catSize)
                StudioToggle(title: "Talks now and then", isOn: $model.config.gadgets.catTalks)
            }
        }
    }
}

// MARK: - Menu bar

private struct MenuBarPage: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Stage(surface: .menuBar, height: 170)
        WidgetStrip(surface: .menuBar)
        StudioCard(title: "Text length") {
            ChipPicker(options: [
                .init(value: 14, title: "Short"),
                .init(value: 28, title: "Medium"),
                .init(value: 44, title: "Long")
            ], selection: Binding(
                get: { [14, 28, 44].min { abs($0 - model.config.menuBar.maxLength) < abs($1 - model.config.menuBar.maxLength) } ?? 28 },
                set: { model.config.menuBar.maxLength = $0 }
            ))
        }
        StudioCard(title: "Behavior") {
            VStack(spacing: 14) {
                StudioToggle(title: "Show menu bar items", isOn: $model.config.menuBar.isEnabled)
                StudioToggle(title: "Show the Tact icon", isOn: $model.config.menuBar.showsTactIcon)
                StudioToggle(title: "Show symbols", isOn: $model.config.menuBar.showsIcons)
                StudioToggle(title: "Use the Tact font", isOn: $model.config.menuBar.useStyleFont)
            }
        }
    }
}

// MARK: - Look

private struct LookPage: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var wallpaper: WallpaperProvider
    @ObservedObject private var state = StudioState.shared

    private var scope: StyleScope { state.lookScope }

    private var scopeOptions: [ChipPicker<StyleScope>.Option] {
        var options: [ChipPicker<StyleScope>.Option] = [
            .init(value: .global, title: "Everything", symbol: "square.stack.3d.up"),
            .init(value: .segment(.dock), title: "Dock", symbol: Surface.dock.symbol),
            .init(value: .segment(.desktop), title: "Desktop", symbol: Surface.desktop.symbol),
            .init(value: .segment(.menuBar), title: "Menu Bar", symbol: Surface.menuBar.symbol)
        ]
        if case .widget(let id) = scope, let widget = model.widget(id: id) {
            options.append(.init(value: scope, title: widget.kind.title, symbol: widget.kind.symbol))
        }
        return options
    }

    /// Reads and writes one field of the level being edited.
    private func field<Value>(_ keyPath: WritableKeyPath<StyleOverrides, Value?>) -> Binding<Value?> {
        Binding(
            get: { model.overrides(for: scope)[keyPath: keyPath] },
            set: { value in
                var o = model.overrides(for: scope)
                o[keyPath: keyPath] = value
                model.setOverrides(o, for: scope)
            }
        )
    }

    var body: some View {
        let resolved = model.resolvedStyle(for: scope)
        StudioCard(title: "Change the look of") {
            HStack(alignment: .center) {
                ChipPicker(options: scopeOptions, selection: $state.lookScope)
                Spacer()
                if !model.overrides(for: scope).isEmpty {
                    Button("Reset") { model.setOverrides(StyleOverrides(), for: scope) }
                        .controlSize(.small)
                }
            }
        }

        StudioCard(title: "Themes", caption: "Pick one as a starting point, then change any detail below.") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(ThemePreset.all) { preset in
                    ThemeSwatch(preset: preset, selected: model.overrides(for: scope) == preset.overrides) {
                        model.setOverrides(preset.overrides, for: scope)
                    }
                }
            }
        }

        SavedLooksCard(scope: scope)

        StudioCard(title: "Material") {
            ChipPicker(
                options: SurfaceMaterial.allCases.map { .init(value: $0, title: $0.title, symbol: $0.symbol) },
                selection: Binding(get: { resolved.material }, set: { field(\.material).wrappedValue = $0 })
            )
            if resolved.material == .glass {
                ChipPicker(options: GlassVariant.allCases.map { .init(value: $0, title: $0.title) },
                           selection: Binding(get: { resolved.glassVariant }, set: { field(\.glassVariant).wrappedValue = $0 }))
            }
        }

        StudioCard(title: "Colors") {
            VStack(alignment: .leading, spacing: 14) {
                if resolved.material.usesColor {
                    SwatchRow(title: "Surface", color: Binding(get: { resolved.solidColor }, set: { field(\.solidColor).wrappedValue = $0 }),
                              wallpaper: wallpaper.averageColor)
                } else if resolved.material.usesGradient {
                    SwatchRow(title: "From", color: Binding(get: { resolved.gradientStart }, set: { field(\.gradientStart).wrappedValue = $0 }),
                              wallpaper: wallpaper.averageColor)
                    SwatchRow(title: "To", color: Binding(get: { resolved.gradientEnd }, set: { field(\.gradientEnd).wrappedValue = $0 }),
                              wallpaper: nil)
                } else if resolved.material == .glass || resolved.material == .vibrancy {
                    SwatchRow(title: "Tint", color: Binding(
                        get: { resolved.tintMode == .off ? nil : resolved.tintColor },
                        set: { value in
                            var o = model.overrides(for: scope)
                            o.tintMode = value == nil ? .off : .color
                            o.tintColor = value
                            model.setOverrides(o, for: scope)
                        }
                    ), wallpaper: wallpaper.averageColor, allowsNone: true)
                }
                SwatchRow(title: "Highlight", color: Binding(get: { resolved.spotColor }, set: { field(\.spotColor).wrappedValue = $0 }),
                          wallpaper: nil, allowsNone: true)
            }
        }

        StudioCard(title: "Details") {
            VStack(alignment: .leading, spacing: 14) {
                LabeledChips(title: "Corners") {
                    ChipPicker(options: [
                        .init(value: 0.0, title: "Sharp"), .init(value: 0.3, title: "Square"), .init(value: 0.7, title: "Soft"),
                        .init(value: 1.0, title: "Round"), .init(value: 1.5, title: "Pill")
                    ], selection: Binding(
                        get: { [0.0, 0.3, 0.7, 1.0, 1.5].min { abs($0 - resolved.roundness) < abs($1 - resolved.roundness) } ?? 1 },
                        set: { field(\.roundness).wrappedValue = $0 }
                    ))
                }
                LabeledChips(title: "Icons") {
                    ChipPicker(options: IconStyle.allCases.map { .init(value: $0, title: $0.title) },
                               selection: Binding(get: { resolved.iconStyle }, set: { field(\.iconStyle).wrappedValue = $0 }))
                }
                LabeledChips(title: "Layout") {
                    ChipPicker(options: ItemLayout.allCases.map { .init(value: $0, title: $0.title) },
                               selection: Binding(get: { resolved.itemLayout }, set: { field(\.itemLayout).wrappedValue = $0 }))
                }
                LabeledChips(title: "Running") {
                    ChipPicker(options: IndicatorStyle.allCases.map { .init(value: $0, title: $0.title) },
                               selection: Binding(get: { resolved.indicator }, set: { field(\.indicator).wrappedValue = $0 }))
                }
                LabeledChips(title: "Rings") {
                    ChipPicker(options: RingShape.allCases.map { .init(value: $0, title: $0.title) },
                               selection: Binding(get: { resolved.ringShape }, set: { field(\.ringShape).wrappedValue = $0 }))
                }
                LabeledChips(title: "Grain") {
                    ChipPicker(options: [
                        .init(value: 0.0, title: "Off"), .init(value: 0.06, title: "Light"), .init(value: 0.14, title: "Strong")
                    ], selection: Binding(
                        get: { [0.0, 0.06, 0.14].min { abs($0 - resolved.grain) < abs($1 - resolved.grain) } ?? 0 },
                        set: { field(\.grain).wrappedValue = $0 }
                    ))
                }
                LabeledChips(title: "Font") {
                    ChipPicker(options: FontChoice.builtIns.map { .init(value: $0, title: $0.title) },
                               selection: Binding(get: { resolved.typeface }, set: { field(\.typeface).wrappedValue = $0 }))
                }
                LabeledChips(title: "Text") {
                    ChipPicker(options: ContentTone.allCases.map { .init(value: $0, title: $0.title) },
                               selection: Binding(get: { resolved.tone }, set: { field(\.tone).wrappedValue = $0 }))
                }
                LabeledChips(title: "Mode") {
                    ChipPicker(options: AppearanceMode.allCases.map { .init(value: $0, title: $0.title) },
                               selection: $model.config.general.appearance)
                }
                LabeledChips(title: "Shadow") {
                    ChipPicker(options: [.init(value: true, title: "On"), .init(value: false, title: "Off")],
                               selection: Binding(get: { resolved.shadow }, set: { field(\.shadow).wrappedValue = $0 }))
                }
            }
        }
    }
}

private struct LabeledChips<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            content
        }
    }
}

/// Saved Docks: look, apps and size under a name, switched with one click.
private struct DockPresetsCard: View {
    @EnvironmentObject private var model: TactModel
    @State private var naming = false
    @State private var newName = ""
    @State private var renaming: DockPreset?
    @State private var renameText = ""

    var body: some View {
        StudioCard(title: "Presets", caption: "Save the Dock as it is (theme, apps and their order, size) and switch between setups. Right-click a preset to update, rename or delete it.") {
            VStack(alignment: .leading, spacing: 12) {
                FlowRow(spacing: 8) {
                    ForEach(model.dockPresets) { preset in
                        chip(preset)
                    }
                    if naming {
                        HStack(spacing: 6) {
                            TextField("Name", text: $newName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 150)
                                .onSubmit(save)
                            Button("Save", action: save)
                                .controlSize(.small)
                                .keyboardShortcut(.defaultAction)
                            Button("Cancel") { naming = false }
                                .controlSize(.small)
                        }
                    } else {
                        Button {
                            newName = ""
                            naming = true
                        } label: {
                            Label("Save Current Dock", systemImage: "plus")
                                .font(.system(size: 12.5, weight: .medium))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(Capsule().strokeBorder(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let active = model.activeDockPreset, !model.dockMatches(active) {
                    HStack(spacing: 8) {
                        Image(systemName: "pencil.circle")
                            .foregroundStyle(.secondary)
                        Text("Changed since you picked \(active.name).")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Button("Update \(active.name)") { model.updateDockPreset(active.id) }
                            .controlSize(.small)
                    }
                }
            }
        }
        .alert("Rename Preset", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Rename") {
                if let renaming { model.renameDockPreset(renaming.id, to: renameText) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func save() {
        model.saveDockPreset(named: newName)
        naming = false
    }

    private func chip(_ preset: DockPreset) -> some View {
        let selected = model.activeDockPreset?.id == preset.id
        return Button {
            model.applyDockPreset(preset.id)
        } label: {
            HStack(spacing: 6) {
                PresetDots(preset: preset)
                Text(preset.name)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(selected ? Color.black : Color.white.opacity(0.85))
            .background(Capsule().fill(selected ? Color.white : Color.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(selected ? 0 : 0.1), lineWidth: 0.5))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Update with Current Dock") { model.updateDockPreset(preset.id) }
            Button("Rename…") {
                renameText = preset.name
                renaming = preset
            }
            Divider()
            Button("Delete", role: .destructive) { model.deleteDockPreset(preset.id) }
        }
        .help("\(preset.pinnedApps.filter { $0 != "spacer" }.count) apps")
    }
}

/// A preset's first app icons, small, so the chips are told apart at a glance.
private struct PresetDots: View {
    let preset: DockPreset

    var body: some View {
        HStack(spacing: -4) {
            ForEach(Array(preset.pinnedApps.filter { $0 != "spacer" }.prefix(3).enumerated()), id: \.offset) { _, path in
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .frame(width: 16, height: 16)
            }
        }
    }
}

/// Looks you made yourself, kept under a name and put back with one click.
private struct SavedLooksCard: View {
    let scope: StyleScope
    @EnvironmentObject private var model: TactModel
    @State private var naming = false
    @State private var newName = ""
    @State private var renaming: SavedLook?
    @State private var renameText = ""

    /// What picking a look changes, in words.
    private var place: String {
        switch scope {
        case .global: return "everything"
        case .segment(.dock): return "the Dock"
        case .segment(.desktop): return "the desktop"
        case .segment(.menuBar): return "the menu bar"
        case .widget: return "this widget"
        }
    }

    var body: some View {
        StudioCard(
            title: "Your Looks",
            caption: "Save the look you made and switch back to it with one click, here or from Tact's menu. Picking one here changes \(place). Right-click a look to update, rename or delete it."
        ) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(model.savedLooks) { look in
                    ThemeSwatch(
                        preset: ThemePreset(id: look.id.uuidString, name: look.name, overrides: look.style),
                        selected: model.scope(scope, matches: look)
                    ) {
                        model.applyLook(look.id, to: scope)
                    }
                    .contextMenu {
                        Button("Update with Current Look") { model.updateLook(look.id, from: scope) }
                        Button("Rename…") {
                            renameText = look.name
                            renaming = look
                        }
                        Divider()
                        Button("Delete", role: .destructive) { model.deleteLook(look.id) }
                    }
                    .help(look.origin.map { "Made for the \($0.title.lowercased())" } ?? "Made for everything")
                }
                saveTile
            }
        }
        .alert("Rename Look", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Rename") {
                if let renaming { model.renameLook(renaming.id, to: renameText) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private var saveTile: some View {
        Button {
            newName = ""
            naming = true
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(height: 78)
                    .overlay {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.7))
                    }
                Text("Save Current Look")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.75))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .alert("Save Look", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Save") { model.saveLook(named: newName, from: scope) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Keeps the look of \(place) as it is now.")
        }
    }
}

/// A theme drawn with its own material: a little Dock with real app icons
/// on your wallpaper, so the themes differ the way they will on screen.
private struct ThemeSwatch: View {
    let preset: ThemePreset
    let selected: Bool
    let action: () -> Void
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var apps: DockAppsService
    @EnvironmentObject private var wallpaper: WallpaperProvider

    private var icons: [DockApp] {
        Array(apps.slots.compactMap { slot -> DockApp? in
            if case .app(let app) = slot { return app }
            return nil
        }.prefix(3))
    }

    var body: some View {
        let style = preset.resolved
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack {
                    backdrop
                    miniDock(style)
                }
                .frame(height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(selected ? Color.white : Color.white.opacity(0.1), lineWidth: selected ? 2 : 0.5)
                }
                Text(preset.name)
                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.75))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Your wallpaper, toned down; a neutral grey without one.
    @ViewBuilder
    private var backdrop: some View {
        if let image = wallpaper.image {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .overlay(Color.black.opacity(0.18))
        } else {
            LinearGradient(colors: [Color(white: 0.24), Color(white: 0.14)], startPoint: .top, endPoint: .bottom)
        }
    }

    private func miniDock(_ style: ResolvedStyle) -> some View {
        let icon: CGFloat = 20
        return HStack(spacing: [.sheet, .shelf, .stage].contains(style.itemLayout) ? 5 : 8) {
            ForEach(Array(icons.enumerated()), id: \.offset) { index, app in
                DockIcon(image: apps.icon(for: app), key: app.bundleID ?? app.id, name: app.name, size: icon)
                    .itemBackdrop(style, size: icon, inset: 2.5, appearance: model.appearance)
                    .shelfReflection(style, size: icon)
                    // The first two show how running apps are marked.
                    .overlay(alignment: .bottom) {
                        if index < 2 {
                            RunningIndicator(size: icon)
                                .scaleEffect(0.75)
                                .offset(y: 5)
                        }
                    }
            }
            RingView(progress: 0.68, lineWidth: 3, tint: style.accentTint)
                .frame(width: icon, height: icon)
                .itemBackdrop(style, size: icon, inset: 2.5, appearance: model.appearance)
            Text("Aa")
                .font(style.titleFont(13))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .environment(\.tactStyle, style)
        .modifier(OptionalColorScheme(scheme: style.preferredScheme(appearance: model.appearance)))
        .background {
            switch style.itemLayout {
            case .floating:
                EmptyView()
            case .shelf:
                ShelfBackdrop(style: style, height: 14, appearance: model.appearance)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            case .stage:
                StageBackdrop(style: style, radius: style.radius(11), appearance: model.appearance)
            default:
                Color.clear.tactSurface(style, radius: style.radius(11), appearance: model.appearance)
            }
        }
    }
}

/// A row of color dots, the wallpaper's main color and a custom picker.
private struct SwatchRow: View {
    let title: String
    @Binding var color: RGBA?
    let wallpaper: RGBA?
    var allowsNone = false

    static let palette: [UInt32] = [
        0xF4F1EA, 0xDCE1E5, 0x8E8E93, 0x1C1C1E, 0x0E1013, 0xFF5F1A,
        0xFF3B30, 0xF0287A, 0xBF5AF2, 0x5E5CE6, 0x0A84FF, 0x40C8E0, 0x30D158, 0xFFD60A
    ]

    var body: some View {
        HStack(spacing: 14) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            HStack(spacing: 7) {
                if allowsNone {
                    dot(nil) {
                        Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 1)
                            .overlay(Rectangle().fill(Color.white.opacity(0.5)).frame(width: 1.2).rotationEffect(.degrees(45)))
                    }
                }
                if let wallpaper {
                    dot(wallpaper) {
                        Circle().fill(wallpaper.color)
                            .overlay(Image(systemName: "photo").font(.system(size: 8, weight: .bold)).foregroundStyle(.white))
                    }
                    .help("Main color of your wallpaper")
                }
                ForEach(Self.palette, id: \.self) { hex in
                    let rgba = RGBA(hex: hex)
                    dot(rgba) { Circle().fill(rgba.color) }
                }
                ColorPicker(title, selection: Binding(
                    get: { (color ?? RGBA(hex: 0x0A84FF)).color },
                    set: { color = RGBA($0) }
                ), supportsOpacity: false)
                .labelsHidden()
            }
        }
    }

    private func dot<Fill: View>(_ value: RGBA?, @ViewBuilder fill: () -> Fill) -> some View {
        let selected = value.map { v in color.map { abs($0.r - v.r) + abs($0.g - v.g) + abs($0.b - v.b) < 0.02 } ?? false } ?? (color == nil)
        return Button { color = value } label: {
            fill()
                .frame(width: 20, height: 20)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
                .padding(2.5)
                .overlay(Circle().strokeBorder(selected ? Color.white : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Wallpaper

private struct WallpaperPage: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var wallpaper: WallpaperProvider
    @StateObject private var library = WallpaperLibrary.shared

    var body: some View {
        StudioCard {
            HStack(spacing: 18) {
                Group {
                    if let image = wallpaper.image {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Color.gray.opacity(0.3)
                    }
                }
                .frame(width: 240, height: 140)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Current wallpaper").font(.system(size: 14, weight: .semibold))
                    Button("Choose Picture…") { library.choosePicture() }
                    Button("Add Folder…") { library.addFolder() }
                    Button("Match the Look to the Wallpaper") { matchLook() }
                        .disabled(wallpaper.averageColor == nil)
                        .help("Uses the wallpaper's main color as tint and highlight")
                }
                Spacer()
            }
        }
        ForEach(library.sections) { section in
            StudioCard(title: section.title) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(section.urls, id: \.self) { url in
                        WallpaperThumb(url: url, current: library.currentURL == url) {
                            library.apply(url)
                        }
                    }
                }
            }
        }
        if library.sections.isEmpty {
            StudioCard(caption: "No pictures found yet. Choose one or add a folder with your wallpapers.") { EmptyView() }
        }
    }

    private func matchLook() {
        guard let color = wallpaper.averageColor else { return }
        var o = model.config.globalStyle
        o.tintMode = .color
        o.tintColor = color
        o.spotColor = color.shifted(0.35)
        model.config.globalStyle = o
    }
}

private struct WallpaperThumb: View {
    let url: URL
    let current: Bool
    let action: () -> Void
    @State private var image: NSImage?

    var body: some View {
        Button(action: action) {
            ZStack {
                Color.white.opacity(0.06)
                if let image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(current ? Color.white : Color.white.opacity(0.08), lineWidth: current ? 2 : 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(url.deletingPathExtension().lastPathComponent)
        .task(id: url) { image = await WallpaperLibrary.thumbnail(for: url) }
    }
}

/// Finds wallpapers and sets them.
@MainActor
final class WallpaperLibrary: ObservableObject {
    static let shared = WallpaperLibrary()

    struct Section: Identifiable {
        var id: String { title }
        var title: String
        var urls: [URL]
    }

    @Published private(set) var sections: [Section] = []
    @Published private(set) var currentURL: URL?

    private static let foldersKey = "TactWallpaperFolders"
    private static let imageTypes: Set<String> = ["heic", "jpg", "jpeg", "png", "tiff", "webp"]

    private init() { reload() }

    func reload() {
        currentURL = NSScreen.screens.first.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
        var result: [Section] = []
        for path in UserDefaults.standard.stringArray(forKey: Self.foldersKey) ?? [] {
            let urls = Self.images(in: URL(fileURLWithPath: path))
            if !urls.isEmpty { result.append(Section(title: URL(fileURLWithPath: path).lastPathComponent, urls: urls)) }
        }
        let system = Self.images(in: URL(fileURLWithPath: "/System/Library/Desktop Pictures"))
            + Self.images(in: URL(fileURLWithPath: "/Library/Desktop Pictures"))
        if !system.isEmpty { result.append(Section(title: "macOS", urls: system)) }
        sections = result
    }

    private static func images(in folder: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return items.filter { imageTypes.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    func apply(_ url: URL) {
        for screen in NSScreen.screens {
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
        }
        currentURL = url
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { WallpaperProvider.shared.refresh() }
    }

    func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        apply(url)
    }

    func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var folders = UserDefaults.standard.stringArray(forKey: Self.foldersKey) ?? []
        if !folders.contains(url.path) { folders.insert(url.path, at: 0) }
        UserDefaults.standard.set(folders, forKey: Self.foldersKey)
        reload()
    }

    static func thumbnail(for url: URL) async -> NSImage? {
        await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 360,
                kCGImageSourceCreateThumbnailWithTransform: true
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }.value
    }
}

/// Preset sizes, or any size with the slider.
private struct BarSizeCard: View {
    @EnvironmentObject private var model: TactModel
    @State private var custom = false

    private static let presets: [(String, Double)] = [("Small", 44), ("Medium", 54), ("Large", 66), ("Huge", 80)]

    private var size: Binding<Double> { $model.config.dock.barIconSize }

    var body: some View {
        let isPreset = Self.presets.contains { $0.1 == model.config.dock.barIconSize }
        StudioCard(title: "Size") {
            VStack(alignment: .leading, spacing: 14) {
                ChipPicker(
                    options: Self.presets.map { .init(value: $0.1, title: $0.0) } + [.init(value: -1, title: "Custom", symbol: "slider.horizontal.3")],
                    selection: Binding(
                        get: { (custom || !isPreset) ? -1 : model.config.dock.barIconSize },
                        set: { value in
                            if value < 0 { custom = true } else { custom = false; size.wrappedValue = value }
                        }
                    )
                )
                if custom || !isPreset {
                    HStack(spacing: 12) {
                        Image(systemName: "app").font(.system(size: 11)).foregroundStyle(.secondary)
                        Slider(value: size, in: 28...110, step: 1)
                        Image(systemName: "app").font(.system(size: 18)).foregroundStyle(.secondary)
                        Text("\(Int(model.config.dock.barIconSize)) pt")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .frame(width: 48, alignment: .trailing)
                    }
                }
                LabeledChips(title: "Edge gap") {
                    ChipPicker(options: [
                        .init(value: 0.0, title: "None"), .init(value: 4.0, title: "Small"), .init(value: 10.0, title: "Large")
                    ], selection: Binding(
                        get: { [0.0, 4.0, 10.0].min { abs($0 - model.config.dock.barBottomGap) < abs($1 - model.config.dock.barBottomGap) } ?? 4 },
                        set: { model.config.dock.barBottomGap = $0 }
                    ))
                }
            }
        }
        .onAppear { custom = !isPreset }
    }
}

/// Which screen the Dock is on.
private struct BarScreenCard: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        let names = NSScreen.screens.map(\.localizedName)
        if names.count > 1 || model.config.dock.barScreen != "main" {
            StudioCard(title: "Screen", caption: "\"Follows the pointer\" works like the macOS Dock: push the pointer against a screen's bottom edge.") {
                ChipPicker(
                    options: [.init(value: "main", title: "Main screen", symbol: "display"),
                              .init(value: "pointer", title: "Follows the pointer", symbol: "cursorarrow.motionlines")]
                        + names.map { .init(value: $0, title: $0, symbol: "display.2") },
                    selection: $model.config.dock.barScreen
                )
            }
        }
    }
}
