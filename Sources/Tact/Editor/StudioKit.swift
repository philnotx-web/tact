import SwiftUI
import AppKit

// MARK: - The Tact window, in Apple's design
//
// After System Settings on macOS 26: a sidebar of Liquid Glass floating over the
// window, with a search field and coloured symbol tiles in groups; on the right the
// page with a large title and its settings in grouped, rounded sections whose rows
// are divided by hairlines. Pickers are segmented controls with a sliding thumb.

/// The pages of the Tact window.
enum StudioPage: String, CaseIterable, Identifiable {
    case dock, desktop, menuBar, clock, ambience, gadgets, look, wallpaper, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dock: return "Dock"
        case .desktop: return "Desktop"
        case .menuBar: return "Menu Bar"
        case .clock: return "Clock"
        case .ambience: return "Ambience"
        case .gadgets: return "Gadgets"
        case .look: return "Look"
        case .wallpaper: return "Wallpaper"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .dock: return "dock.rectangle"
        case .desktop: return "square.grid.2x2.fill"
        case .menuBar: return "menubar.rectangle"
        case .clock: return "clock.fill"
        case .ambience: return "sparkles"
        case .gadgets: return "pawprint.fill"
        case .look: return "paintpalette.fill"
        case .wallpaper: return "photo.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// The colour of its tile in the sidebar, like the panes of System Settings.
    var tint: (Color, Color) {
        func c(_ hex: UInt32) -> Color { RGBA(hex: hex).color }
        switch self {
        case .dock: return (c(0x3A9BFF), c(0x0A5FE0))
        case .desktop: return (c(0x5AC8FA), c(0x1C8FD8))
        case .menuBar: return (c(0xA2A2A8), c(0x6C6C72))
        case .clock: return (c(0x7D7AFF), c(0x4B48D6))
        case .ambience: return (c(0x4FC3F7), c(0x2A6FDB))
        case .gadgets: return (c(0xFF6B8A), c(0xE0365A))
        case .look: return (c(0xD07BFF), c(0x9B3FE0))
        case .wallpaper: return (c(0x4FD8C4), c(0x17A08E))
        case .settings: return (c(0x9A9AA0), c(0x5F5F66))
        }
    }

    var subtitle: String {
        switch self {
        case .dock: return "Your apps and widgets at the bottom of the screen."
        case .desktop: return "Widgets that sit on your desktop, behind your windows."
        case .menuBar: return "Small live items next to the clock."
        case .clock: return "A clock like the one on your iPhone's Lock Screen, on your desktop."
        case .ambience: return "Quiet motion over your wallpaper: dust, snow, embers, fireflies, waves or fish."
        case .gadgets: return "Small companions that live on your Mac."
        case .look: return "One look for everything, or a different one per place."
        case .wallpaper: return "Change your desktop picture without leaving Tact."
        case .settings: return "Scenes, fonts, haptics, shortcuts and more."
        }
    }

    /// Words the search finds this page by.
    var keywords: String {
        switch self {
        case .dock: return "apps trash downloads bar shelf size magnify presets running hide 3d icons animation motion hover launch spin"
        case .desktop: return "widgets snap lock arrange"
        case .menuBar: return "status items text length"
        case .clock: return "lock screen time font weight numerals depth glass date"
        case .ambience: return "animation particles dust snow embers fire flames fireflies waves fish motion"
        case .gadgets: return "cat pet pixel companion"
        case .look: return "theme material glass color colour font corners icons liquid vitrine"
        case .wallpaper: return "background picture image"
        case .settings: return "scenes fonts haptics shortcuts login permissions about theme files"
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

    /// The sidebar's groups.
    static let groups: [(String?, [StudioPage])] = [
        (nil, [.dock, .desktop, .menuBar]),
        ("On your desktop", [.clock, .ambience, .gadgets]),
        ("Appearance", [.look, .wallpaper]),
        (nil, [.settings])
    ]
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
            StudioSidebar()
                .padding(.leading, 8)
                .padding(.vertical, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(page: state.page)
                    page
                }
                .padding(.horizontal, 32)
                .padding(.top, 44)
                .padding(.bottom, 44)
                .frame(maxWidth: 980, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            .id(state.page)
        }
        // The sidebar reaches up under the window's buttons, as on macOS 26.
        .ignoresSafeArea(.container, edges: .top)
        .background(StudioBackdrop())
        .overlay {
            if onboarding.isShown { OnboardingView().transition(.opacity) }
        }
        .environment(\.colorScheme, .dark)
        .tint(Color(red: 0.24, green: 0.56, blue: 1))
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
        case .clock: ClockPage()
        case .ambience: AmbiencePage()
        case .gadgets: GadgetsPage()
        case .look: LookPage()
        case .wallpaper: WallpaperPage()
        case .settings: SettingsPage()
        }
    }
}

/// The page's tile, title and one line about it.
private struct PageHeader: View {
    let page: StudioPage

    var body: some View {
        HStack(spacing: 14) {
            SymbolTile(symbol: page.symbol, tint: page.tint, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(page.title)
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                Text(page.subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 2)
    }
}

/// A symbol on a small rounded square of colour, like the panes in System Settings.
struct SymbolTile: View {
    let symbol: String
    let tint: (Color, Color)
    var size: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(LinearGradient(colors: [tint.0, tint.1], startPoint: .top, endPoint: .bottom))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.05)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.6)
            }
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
    }
}

/// Your wallpaper, blurred and darkened, behind the whole window.
private struct StudioBackdrop: View {
    @EnvironmentObject private var wallpaper: WallpaperProvider

    var body: some View {
        ZStack {
            Color(red: 0.075, green: 0.075, blue: 0.085)
            if let image = wallpaper.blurred ?? wallpaper.image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .saturation(1.1)
                    .opacity(0.42)
            }
            LinearGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(0.62)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Sidebar

private struct StudioSidebar: View {
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var state = StudioState.shared
    @State private var query = ""
    @FocusState private var searching: Bool

    private var matches: [StudioPage] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return StudioPage.allCases }
        return StudioPage.allCases.filter { ($0.title + " " + $0.subtitle + " " + $0.keywords).lowercased().contains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Room for the window's buttons.
            Color.clear.frame(height: 38)
            searchField
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            SceneRow()
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if query.isEmpty {
                        ForEach(Array(StudioPage.groups.enumerated()), id: \.offset) { _, group in
                            VStack(alignment: .leading, spacing: 1) {
                                if let title = group.0 {
                                    Text(title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 10)
                                        .padding(.bottom, 4)
                                }
                                ForEach(group.1) { row($0) }
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(matches) { row($0) }
                            if matches.isEmpty {
                                Text("No Results").font(.system(size: 12)).foregroundStyle(.secondary).padding(10)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.never)
            Spacer(minLength: 0)
            HideRow()
                .padding(10)
        }
        .frame(width: 232)
        .background {
            ZStack {
                VisualEffectBackground(material: .sidebar)
                Color.white.opacity(0.025)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05), Color.white.opacity(0.1)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.7)
        }
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searching)
                .onSubmit { if let first = matches.first { select(first) } }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(searching ? 0.1 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(searching ? 0.25 : 0.06), lineWidth: 0.6))
    }

    /// Like System Settings: the page changes at once, without a crossfade.
    private func select(_ page: StudioPage) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { state.page = page }
    }

    private func row(_ page: StudioPage) -> some View {
        SidebarRow(page: page, selected: state.page == page) { select(page) }
    }
}

private struct SidebarRow: View {
    let page: StudioPage
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                SymbolTile(symbol: page.symbol, tint: page.tint, size: 22)
                Text(page.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.92))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .frame(height: 32)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.85) : (hovering ? Color.white.opacity(0.06) : Color.clear))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// The scene in use, and a menu to switch or add one.
private struct SceneRow: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Menu {
            ForEach(model.config.scenes) { scene in
                Button {
                    model.activateScene(scene.id)
                } label: {
                    Label(scene.name, systemImage: scene.id == model.config.activeSceneID ? "checkmark" : scene.symbol)
                }
            }
            Divider()
            Button("New Scene") { model.addScene() }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.18)], startPoint: .top, endPoint: .bottom))
                    Image(systemName: model.activeScene.symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.activeScene.name).font(.system(size: 13, weight: .semibold))
                    Text("Scene · ⌃⌥⌘S").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help("A scene remembers which widgets are where.")
    }
}

/// Hide everything for a moment.
private struct HideRow: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Button {
            model.isHidden.toggle()
            Haptics.play(model.config.general.hapticSurface)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: model.isHidden ? "eye.slash" : "eye").frame(width: 18)
                Text(model.isHidden ? "Show Tact" : "Hide Tact").font(.system(size: 12, weight: .medium))
                Spacer()
                Text("⌃⌥⌘T").font(.system(size: 11)).foregroundStyle(.tertiary)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Building blocks

/// A group of related settings: its title above, the settings in a rounded section.
struct StudioCard<Content: View>: View {
    var title: String?
    var caption: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 4)
            }
            VStack(alignment: .leading, spacing: 12) {
                if let caption {
                    Text(caption)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { SectionBackground() }
        }
    }
}

/// The rounded box of a section: a breath of white on the dark window, a hairline, the light catching its top edge.
struct SectionBackground: View {
    var radius: CGFloat = 12

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.white.opacity(0.055))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.11), Color.white.opacity(0.04)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.6)
            }
    }
}

/// Rows with a hairline between each two, like a grouped form.
struct DividedStack<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        _VariadicView.Tree(DividedRows()) { content }
    }
}

private struct DividedRows: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        VStack(alignment: .leading, spacing: 0) {
            ForEach(children) { child in
                child.padding(.vertical, 8)
                if child.id != last {
                    Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.6)
                }
            }
        }
    }
}

/// A choice of one. Up to five plain options: a segmented control with a sliding thumb.
/// More, or with symbols that need room: rounded tokens that wrap.
struct ChipPicker<Value: Hashable>: View {
    struct Option: Identifiable {
        var id: String { title }
        var value: Value
        var title: String
        var symbol: String? = nil
    }

    let options: [Option]
    @Binding var selection: Value
    @Namespace private var thumb

    var body: some View {
        if options.count <= 5 {
            segmented
        } else {
            tokens
        }
    }

    private var segmented: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    HStack(spacing: 5) {
                        if let symbol = option.symbol {
                            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
                        }
                        Text(option.title).font(.system(size: 12, weight: selected ? .semibold : .regular))
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(height: 24)
                    .foregroundStyle(selected ? Color.black.opacity(0.85) : Color.primary.opacity(0.85))
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.92))
                                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                                .matchedGeometryEffect(id: "thumb", in: thumb)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.6))
    }

    private var tokens: some View {
        FlowRow(spacing: 6) {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = option.value }
                } label: {
                    HStack(spacing: 5) {
                        if let symbol = option.symbol {
                            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
                        }
                        Text(option.title).font(.system(size: 12, weight: selected ? .semibold : .regular))
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.85))
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? Color.accentColor : Color.white.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(selected ? 0.25 : 0.06), lineWidth: 0.6))
                    .contentShape(Rectangle())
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

/// A row with a title, an optional line about it, and a switch.
struct StudioToggle: View {
    let title: String
    var caption: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if let caption {
                    Text(caption).font(.system(size: 11)).foregroundStyle(.secondary)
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

/// A row with a title on the left and any control on the right.
struct StudioRow<Control: View>: View {
    let title: String
    var caption: String? = nil
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if let caption {
                    Text(caption).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
    }
}

/// A slider between two symbols, like the font weight slider on the Lock Screen.
struct StudioSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var low: String
    var high: String
    var valueText: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 13))
                Spacer()
                if let valueText {
                    Text(valueText).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 10) {
                Image(systemName: low).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).frame(width: 18)
                Slider(value: $value, in: range)
                    .controlSize(.small)
                Image(systemName: high).font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary).frame(width: 18)
            }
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
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 38, height: 38)
                    .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.85))
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(selected ? Color.accentColor : Color.white.opacity(0.07)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(caption).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17))
                    .foregroundStyle(selected ? Color.accentColor : Color.white.opacity(0.25))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.09 : (hovering ? 0.065 : 0.045)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor.opacity(0.9) : Color.white.opacity(0.07), lineWidth: selected ? 1.5 : 0.6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// The live preview of a place, on your wallpaper.
struct Stage: View {
    let surface: Surface
    var height: CGFloat = 230

    var body: some View {
        PreviewStage(surface: surface)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.2), Color.white.opacity(0.05)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.7)
            }
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }
}
