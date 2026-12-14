import SwiftUI
import AppKit

// MARK: - Crypto

struct CryptoWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var crypto: CryptoService
    @Environment(\.tactStyle) private var style

    private var coins: [String] { widget.options.cryptoCoins ?? CryptoService.defaultCoins }
    private var primary: String { coins.first ?? "bitcoin" }

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { small } else { list(rows: 3).padding(16) }
        case .tile(let side):
            if widget.size == .small { tile(side) } else { wideTile(side) }
        case .card:
            VStack(alignment: .leading, spacing: 12) {
                list(rows: 8)
                Text("Prices from CoinGecko, every 90 seconds.")
                    .font(style.font(11))
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
        }
    }

    private func changeColor(_ change: Double) -> Color { change >= 0 ? .green : .red }

    private func changeText(_ change: Double) -> String {
        String(format: "%@%.1f%%", change >= 0 ? "+" : "−", abs(change))
    }

    private var small: some View {
        let quote = crypto.quotes[primary]
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                CoinLogo(id: primary, size: 16)
                Text(CryptoService.name(primary)).font(style.titleFont(11)).lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(quote.map { crypto.formatted($0.price) } ?? "–")
                .font(style.font(26, .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            if let quote {
                Text(changeText(quote.change24h) + " · 24h")
                    .font(style.font(12, .medium))
                    .foregroundStyle(changeColor(quote.change24h))
            }
            Sparkline(values: crypto.history[primary] ?? [], tint: changeColor(quote?.change24h ?? 0))
                .frame(height: 30)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(coins.prefix(rows), id: \.self) { id in
                let quote = crypto.quotes[id]
                HStack(spacing: 10) {
                    CoinLogo(id: id, size: 20)
                    Text(CryptoService.ticker(id))
                        .font(style.titleFont(13))
                        .frame(width: 44, alignment: .leading)
                    Sparkline(values: crypto.history[id] ?? [], tint: changeColor(quote?.change24h ?? 0))
                        .frame(height: 20)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(quote.map { crypto.formatted($0.price) } ?? "–")
                            .font(style.font(13, .semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                        if let quote {
                            Text(changeText(quote.change24h))
                                .font(style.font(11, .medium))
                                .foregroundStyle(changeColor(quote.change24h))
                        }
                    }
                    .frame(minWidth: 92, alignment: .trailing)
                }
            }
            if crypto.failed && crypto.quotes.isEmpty {
                Text("Can't reach CoinGecko right now.")
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func tile(_ side: CGFloat) -> some View {
        let quote = crypto.quotes[primary]
        return VStack(spacing: side * 0.02) {
            CoinLogo(id: primary, size: side * 0.26)
            Text(quote.map { crypto.compact($0.price) } ?? "–")
                .font(style.font(side * 0.2, .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let quote {
                Text(changeText(quote.change24h))
                    .font(style.font(side * 0.14, .semibold))
                    .foregroundStyle(changeColor(quote.change24h))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(side * 0.08)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wideTile(_ side: CGFloat) -> some View {
        let quote = crypto.quotes[primary]
        return HStack(spacing: side * 0.14) {
            CoinLogo(id: primary, size: side * 0.48)
            VStack(alignment: .leading, spacing: 1) {
                Text(quote.map { crypto.formatted($0.price) } ?? "–")
                    .font(style.titleFont(max(11, side * 0.24)))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let quote {
                    Text(changeText(quote.change24h) + " · 24h")
                        .font(style.font(max(10, side * 0.17), .medium))
                        .foregroundStyle(changeColor(quote.change24h))
                        .lineLimit(1)
                }
                Sparkline(values: crypto.history[primary] ?? [], tint: changeColor(quote?.change24h ?? 0))
                    .frame(height: side * 0.14)
            }
        }
        .padding(.horizontal, side * 0.16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// A coin's logo. Themes with a highlight color draw it in that color.
struct CoinLogo: View {
    let id: String
    let size: CGFloat

    @EnvironmentObject private var crypto: CryptoService
    @Environment(\.tactStyle) private var style

    var body: some View {
        Group {
            if let image = crypto.logos[id] {
                let logo = Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                if let spot = style.spotColor {
                    logo.grayscale(1).contrast(1.2).colorMultiply(spot.color).brightness(0.06)
                } else {
                    logo
                }
            } else if id == "bitcoin" {
                Image(systemName: "bitcoinsign.circle.fill")
                    .resizable()
                    .foregroundStyle(style.spotColor?.color ?? Color.orange)
            } else {
                Circle()
                    .fill((style.spotColor?.color ?? Color.secondary).opacity(0.35))
                    .overlay(
                        Text(String(CryptoService.ticker(id).prefix(1)))
                            .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
                    )
            }
        }
        .frame(width: size, height: size)
    }
}

/// A small line chart of recent values.
struct Sparkline: View {
    let values: [Double]
    var tint: Color = .accentColor

    var body: some View {
        GeometryReader { geo in
            if values.count >= 2, let low = values.min(), let high = values.max() {
                let range = max(high - low, high * 0.0005)
                Path { path in
                    for (i, value) in values.enumerated() {
                        let x = geo.size.width * CGFloat(i) / CGFloat(values.count - 1)
                        let y = geo.size.height * (1 - CGFloat((value - low) / range))
                        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            } else {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
                }
                .stroke(Color.primary.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
        }
    }
}

// MARK: - Claude limits

struct ClaudeUsageWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var usage: ClaudeUsageService
    @Environment(\.tactStyle) private var style

    static let claudeOrange = Color(red: 0.85, green: 0.47, blue: 0.34)

    private func tint(_ used: Double) -> Color {
        used >= 0.9 ? .red : (used >= 0.7 ? .orange : Self.claudeOrange)
    }

    private func percent(_ window: ClaudeUsageService.Window?) -> String {
        window.map { (usage.estimated ? "≈" : "") + "\(Int(($0.used * 100).rounded()))%" } ?? "–"
    }

    private func resetText(_ window: ClaudeUsageService.Window?) -> String {
        guard let reset = window?.resetsAt else { return "" }
        return "resets in " + Fmt.shortCountdown(to: reset, from: Date())
    }

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { small } else { medium }
        case .tile(let side):
            if widget.size == .small { tile(side) } else { wideTile(side) }
        case .card:
            VStack(alignment: .leading, spacing: 14) {
                medium.frame(height: 130)
                HStack {
                    if let updated = usage.updatedAt {
                        Text(usage.estimated
                             ? "Estimated from your Claude Code sessions"
                             : "Updated \(Fmt.time(updated))" + (usage.source == .server ? "" : " · from Claude Code"))
                            .font(style.font(11))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button("Refresh") { usage.refreshNow() }
                        .controlSize(.small)
                }
                if usage.connection != .connected {
                    ClaudeConnectRow(compact: true)
                }
            }
            .padding(16)
            .onAppear { usage.refreshIfStale() }
        }
    }

    @ViewBuilder
    private var stateMessage: some View {
        switch usage.state {
        case .notSignedIn: Text("Sign in to Claude Code to see your limits.")
        case .expired: Text("Open Claude Code once to renew its login.")
        case .failed: Text("Couldn't load your usage. Check your connection.")
        case .idle, .loading: Text("Loading your limits…")
        case .rateLimited:
            if usage.connection == .notConnected {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Limited by Anthropic.")
                    Button("Connect Claude Code") { try? usage.connectClaudeCode() }
                        .controlSize(.small)
                }
            } else if usage.connection == .connected {
                Text("Connected. Your limits show after Claude Code's next answer.")
            } else if let next = usage.retryAfter, next > Date() {
                Text("Anthropic is limiting requests. Next try in \(Fmt.shortCountdown(to: next, from: Date())).")
            } else {
                Text("Anthropic is limiting requests. Tact tries again soon.")
            }
        case .ready: Text("No limits reported for this plan.")
        }
    }

    private var hasData: Bool { usage.fiveHour != nil || usage.weekly != nil }

    private func ring(_ window: ClaudeUsageService.Window?, title: String, size: CGFloat) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RingView(progress: window?.used ?? 0, lineWidth: size * 0.09, tint: tint(window?.used ?? 0))
                Text(percent(window))
                    .font(style.font(size * 0.24, .semibold))
                    .monospacedDigit()
            }
            .frame(width: size, height: size)
            VStack(spacing: 0) {
                Text(title).font(style.font(12, .medium))
                Text(resetText(window))
                    .font(style.font(10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetCaption(symbol: "sparkle", text: "Claude")
            Spacer(minLength: 0)
            if hasData {
                usageRow("5 hours", usage.fiveHour)
                usageRow("This week", usage.weekly)
            } else {
                stateMessage
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func usageRow(_ title: String, _ window: ClaudeUsageService.Window?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(style.font(12, .medium))
                Spacer()
                Text(percent(window))
                    .font(style.font(13, .semibold))
                    .monospacedDigit()
            }
            ProgressBarView(progress: window?.used ?? 0, height: 5, tint: tint(window?.used ?? 0))
                .frame(height: 5)
            Text(resetText(window))
                .font(style.font(10))
                .foregroundStyle(.secondary)
        }
    }

    private var medium: some View {
        HStack(spacing: 24) {
            if hasData {
                ring(usage.fiveHour, title: "5 hours", size: 74)
                ring(usage.weekly, title: "This week", size: 74)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    WidgetCaption(symbol: "sparkle", text: "Claude")
                    stateMessage
                        .font(style.font(13))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tile(_ side: CGFloat) -> some View {
        ZStack {
            RingView(progress: usage.weekly?.used ?? 0, lineWidth: side * 0.06, tint: tint(usage.weekly?.used ?? 0).opacity(0.6))
                .padding(side * 0.08)
            RingView(progress: usage.fiveHour?.used ?? 0, lineWidth: side * 0.07, tint: tint(usage.fiveHour?.used ?? 0))
                .padding(side * 0.2)
            VStack(spacing: 0) {
                Image(systemName: "sparkle")
                    .font(.system(size: side * 0.12, weight: .bold))
                    .foregroundStyle(Self.claudeOrange)
                Text(hasData ? percent(usage.fiveHour) : "–")
                    .font(style.font(side * 0.16, .semibold))
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wideTile(_ side: CGFloat) -> some View {
        HStack(spacing: side * 0.14) {
            Image(systemName: "sparkle")
                .font(.system(size: side * 0.3, weight: .bold))
                .foregroundStyle(Self.claudeOrange)
            VStack(alignment: .leading, spacing: side * 0.06) {
                miniRow("5h", usage.fiveHour, side: side)
                miniRow("Week", usage.weekly, side: side)
            }
        }
        .padding(.horizontal, side * 0.16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func miniRow(_ title: String, _ window: ClaudeUsageService.Window?, side: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(style.font(max(9, side * 0.15), .medium))
                .foregroundStyle(.secondary)
                .frame(width: side * 0.42, alignment: .leading)
            ProgressBarView(progress: window?.used ?? 0, height: 4, tint: tint(window?.used ?? 0))
                .frame(height: 4)
            Text(percent(window))
                .font(style.font(max(9, side * 0.15), .semibold))
                .monospacedDigit()
                .frame(width: side * 0.48, alignment: .trailing)
        }
    }
}

// MARK: - Unread

struct UnreadWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var badges: BadgeService
    @ObservedObject private var guardian = WindowGuard.shared
    @Environment(\.tactStyle) private var style

    private var total: Int { badges.badges.compactMap(\.count).reduce(0, +) }

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { small } else { grid.padding(16) }
        case .tile(let side):
            if widget.size == .small { tile(side) } else { wideTile(side) }
        case .card:
            VStack(alignment: .leading, spacing: 10) {
                WidgetCaption(symbol: "bell.badge", text: "Unread")
                if badges.badges.isEmpty { emptyText } else {
                    ForEach(badges.badges) { badge in row(badge) }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private var emptyText: some View {
        if !guardian.isTrusted {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tact needs Accessibility access to read app badges.")
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    guardian.requestPermission(force: true)
                    guardian.openAccessibilitySettings()
                }
                .controlSize(.small)
            }
        } else {
            Text("All caught up.")
                .font(style.font(12))
                .foregroundStyle(.secondary)
        }
    }

    private func icon(_ badge: BadgeService.Badge) -> NSImage {
        NSWorkspace.shared.icon(forFile: badge.path)
    }

    private func open(_ badge: BadgeService.Badge) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: badge.path), configuration: configuration) { _, _ in }
    }

    private func row(_ badge: BadgeService.Badge) -> some View {
        Button { open(badge) } label: {
            HStack(spacing: 10) {
                Image(nsImage: icon(badge)).resizable().frame(width: 26, height: 26)
                Text(badge.name).font(style.font(13, .medium))
                Spacer()
                BadgeDot(label: badge.label, size: 18)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetCaption(symbol: "bell.badge", text: "Unread")
            Spacer(minLength: 0)
            if badges.badges.isEmpty { emptyText } else {
                Text("\(total)")
                    .font(style.font(40, .semibold))
                    .monospacedDigit()
                HStack(spacing: 6) {
                    ForEach(badges.badges.prefix(4)) { badge in
                        Image(nsImage: icon(badge)).resizable().frame(width: 24, height: 24)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var grid: some View {
        VStack(alignment: .leading, spacing: 10) {
            WidgetCaption(symbol: "bell.badge", text: "Unread")
            if badges.badges.isEmpty { emptyText } else {
                HStack(spacing: 16) {
                    ForEach(badges.badges.prefix(5)) { badge in
                        Button { open(badge) } label: {
                            VStack(spacing: 4) {
                                Image(nsImage: icon(badge)).resizable().frame(width: 42, height: 42)
                                    .overlay(alignment: .topTrailing) { BadgeDot(label: badge.label, size: 18).offset(x: 6, y: -4) }
                                Text(badge.name).font(style.font(11)).lineLimit(1)
                            }
                            .frame(width: 54)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func tile(_ side: CGFloat) -> some View {
        ZStack {
            if let first = badges.badges.first {
                Image(nsImage: icon(first)).resizable().padding(side * 0.14)
                    .overlay(alignment: .topTrailing) {
                        BadgeDot(label: total > 0 ? "\(total)" : first.label, size: side * 0.3)
                            .padding(side * 0.06)
                    }
            } else {
                Image(systemName: "bell")
                    .font(.system(size: side * 0.34, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wideTile(_ side: CGFloat) -> some View {
        HStack(spacing: side * 0.1) {
            if badges.badges.isEmpty {
                Image(systemName: "bell")
                    .font(.system(size: side * 0.3, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(guardian.isTrusted ? "All caught up" : "Needs access")
                    .font(style.font(max(10, side * 0.18), .medium))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(badges.badges.prefix(3)) { badge in
                    Image(nsImage: icon(badge)).resizable()
                        .frame(width: side * 0.6, height: side * 0.6)
                        .overlay(alignment: .topTrailing) { BadgeDot(label: badge.label, size: side * 0.24).offset(x: side * 0.06, y: -side * 0.04) }
                }
            }
        }
        .padding(.horizontal, side * 0.16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The red badge with a count, like on Dock icons.
struct BadgeDot: View {
    let label: String
    var size: CGFloat = 18

    var body: some View {
        Text(label)
            .font(.system(size: size * 0.62, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .padding(.horizontal, size * 0.28)
            .frame(minWidth: size, minHeight: size)
            .background(Capsule().fill(Color(red: 1, green: 0.23, blue: 0.19)))
            .shadow(color: Color.black.opacity(0.25), radius: 1.5, y: 0.5)
    }
}

// MARK: - Equalizer

enum EqualizerStyle: String, Codable, CaseIterable, Identifiable {
    case bars, led, mirror
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bars: return "Bars"
        case .led: return "LED"
        case .mirror: return "Mirror"
        }
    }
    var next: EqualizerStyle {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

struct EqualizerWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var player: NowPlayingService
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var spectrum = SpectrumService.shared
    @Environment(\.tactStyle) private var style
    @Environment(\.tactPreview) private var preview
    @ObservedObject private var power = PowerState.shared

    private var useLive: Bool { (widget.options.eqLive ?? true) && spectrum.isLive }

    private var eqStyle: EqualizerStyle {
        EqualizerStyle(rawValue: widget.options.eqStyle ?? "") ?? .led
    }

    private var playing: Bool { player.info?.isPlaying == true }

    var body: some View {
        switch form {
        case .desktop:
            VStack(alignment: .leading, spacing: 8) {
                WidgetCaption(symbol: "waveform", text: player.info?.title ?? "Equalizer")
                spectrum(bands: widget.size == .small ? 10 : 24)
            }
            .padding(16)
            .contentShape(Rectangle())
            .onTapGesture { cycle() }
        case .tile(let side):
            spectrum(bands: widget.size == .small ? 7 : 16)
                .padding(side * 0.14)
        case .card:
            VStack(alignment: .leading, spacing: 12) {
                WidgetCaption(symbol: "waveform", text: player.info?.title ?? "Nothing playing")
                spectrum(bands: 24).frame(height: 110)
                Picker("Style", selection: Binding(
                    get: { eqStyle },
                    set: { value in model.updateWidget(widget.id) { $0.options.eqStyle = value.rawValue } }
                )) {
                    ForEach(EqualizerStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Toggle("Follow the real sound", isOn: Binding(
                    get: { widget.options.eqLive ?? true },
                    set: { value in model.updateWidget(widget.id) { $0.options.eqLive = value } }
                ))
                .font(style.font(12))
                PlaybackControls(size: 15, spacing: 14)
                    .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
    }

    private func cycle() {
        model.updateWidget(widget.id) { $0.options.eqStyle = eqStyle.next.rawValue }
    }

    /// Drawn in one pass with Canvas: far cheaper than one view per bar or LED.
    private func spectrum(bands: Int) -> some View {
        let paused = !playing || preview || power.reduced
        return TimelineView(.animation(minimumInterval: 1 / 24, paused: paused)) { context in
            let levels: [Double] = {
                if preview { return BeatModel.levels(bands: bands, at: Date(timeIntervalSinceReferenceDate: 1.3), playing: true) }
                if useLive { return spectrum.levels(count: bands) }
                return BeatModel.levels(bands: bands, at: context.date, playing: playing, seed: widget.id.hashValue & 0xF)
            }()
            let accent = style.accentTint
            let dim = Color.primary.opacity(0.08)
            let mode = eqStyle
            Canvas { canvas, size in
                Self.draw(levels, mode: mode, accent: accent, dim: dim, in: canvas, size: size)
            }
        }
    }

    private static func draw(_ levels: [Double], mode: EqualizerStyle, accent: Color, dim: Color, in canvas: GraphicsContext, size: CGSize) {
        let count = CGFloat(levels.count)
        guard count > 0 else { return }
        switch mode {
        case .bars, .mirror:
            let gap = max(2, size.width / count * 0.3)
            let width = max(1, (size.width - gap * (count - 1)) / count)
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [accent, accent.opacity(0.55)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            )
            for (i, level) in levels.enumerated() {
                let height = max(width, size.height * CGFloat(level))
                let x = CGFloat(i) * (width + gap)
                let y = mode == .mirror ? (size.height - height) / 2 : size.height - height
                canvas.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: width / 2), with: shading)
            }
        case .led:
            let segments = max(6, min(14, Int(size.height / 5)))
            let gap = max(1.5, size.width / count * 0.22)
            let width = max(1, (size.width - gap * (count - 1)) / count)
            let segGap: CGFloat = 1.5
            let segHeight = max(1, (size.height - segGap * CGFloat(segments - 1)) / CGFloat(segments))
            for (i, level) in levels.enumerated() {
                let lit = Int((Double(segments) * level).rounded())
                let x = CGFloat(i) * (width + gap)
                for s in 0..<segments {
                    let y = size.height - CGFloat(s + 1) * segHeight - CGFloat(s) * segGap
                    let rect = CGRect(x: x, y: y, width: width, height: segHeight)
                    let color = s < lit ? ledColor(Double(s) / Double(segments - 1)) : dim
                    canvas.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color))
                }
            }
        }
    }

    static func ledColor(_ position: Double) -> Color {
        if position > 0.82 { return Color(red: 1, green: 0.32, blue: 0.24) }
        if position > 0.6 { return Color(red: 1, green: 0.74, blue: 0.2) }
        return Color(red: 0.35, green: 0.9, blue: 0.55)
    }
}

/// Connect or disconnect Tact's status line in Claude Code, which passes the limits on.
struct ClaudeConnectRow: View {
    var compact = false
    @ObservedObject private var usage = ClaudeUsageService.shared
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch usage.connection {
            case .connected:
                if !compact {
                    Text("Claude Code passes your limits on after each answer, through its status line.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                    Button("Disconnect Claude Code") { act { try usage.disconnectClaudeCode() } }
                }
            case .notConnected:
                Text("Connect Claude Code: its status line then shows your limits and passes them to Tact after each answer. No extra requests, no waiting.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Connect Claude Code") { act { try usage.connectClaudeCode() } }
                    .controlSize(compact ? .small : .regular)
            case .otherStatusLine:
                Text("Claude Code has a status line of yours, so Tact reads the limits another way.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(.red)
            }
        }
        .onAppear { usage.readLocal() }
    }

    private func act(_ work: () throws -> Void) {
        do { try work(); problem = nil } catch { problem = error.localizedDescription }
    }
}
