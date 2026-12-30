import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Weather

struct WeatherWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var weather: WeatherService
    @Environment(\.tactStyle) private var style

    private func temp(_ value: Double) -> String { "\(Fmt.whole(value.rounded()))°" }

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { small } else { medium }
        case .tile(let side):
            if widget.size == .small { tile(side) } else { wideTile(side) }
        case .card:
            medium.frame(height: 170)
        }
    }

    @ViewBuilder
    private var missing: some View {
        if (widget.options.weatherCity ?? "").isEmpty {
            Text("Choose your city in the widget's options.")
        } else if weather.failed {
            Text("Couldn't load the weather.")
        } else {
            ProgressView().controlSize(.small)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let report = weather.report {
                let look = WeatherService.describe(report.code, day: report.isDay)
                Text(report.place).font(style.titleFont(13)).lineLimit(1)
                Text(temp(report.temperature))
                    .font(style.font(36, .medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The weather itself, modelled: clouds drift, rain falls.
                    .overlay(alignment: .trailing) {
                        SculptFormView(form: WeatherModel.form(look.symbol), look: WeatherModel.look(WeatherModel.form(look.symbol)), zoom: WeatherModel.zoom(WeatherModel.form(look.symbol)), fps: 20)
                            .frame(width: 78, height: 78)
                            .offset(x: 8, y: 12)
                    }
                Spacer(minLength: 0)
                Text(look.text).font(style.font(12, .medium))
                if let today = report.days.first {
                    Text("H \(temp(today.high))  L \(temp(today.low))")
                        .font(style.font(12))
                        .foregroundStyle(.secondary)
                }
            } else {
                WidgetCaption(symbol: "cloud.sun", text: "Weather")
                Spacer(minLength: 0)
                missing.font(style.font(12)).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            small.frame(width: 150)
            if let report = weather.report {
                VStack(spacing: 4) {
                    ForEach(report.days.dropFirst().prefix(4)) { day in
                        HStack(spacing: 8) {
                            Text(Fmt.shortWeekday(day.date))
                                .font(style.font(12, .medium))
                                .frame(width: 34, alignment: .leading)
                            WeatherPicture(symbol: WeatherService.describe(day.code).symbol, size: 28)
                            Spacer()
                            Text(temp(day.low)).foregroundStyle(.secondary)
                            Text(temp(day.high))
                        }
                        .font(style.font(12))
                        .monospacedDigit()
                    }
                }
                .padding(.vertical, 16)
                .padding(.trailing, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func tile(_ side: CGFloat) -> some View {
        VStack(spacing: 2) {
            if let report = weather.report {
                WeatherPicture(symbol: WeatherService.describe(report.code, day: report.isDay).symbol, size: (side * 0.52).rounded())
                Text(temp(report.temperature))
                    .font(style.font(side * 0.24, .semibold))
                    .monospacedDigit()
            } else {
                Image(systemName: "cloud.sun").font(.system(size: side * 0.32)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wideTile(_ side: CGFloat) -> some View {
        HStack(spacing: side * 0.14) {
            if let report = weather.report {
                let look = WeatherService.describe(report.code, day: report.isDay)
                WeatherPicture(symbol: look.symbol, size: (side * 0.72).rounded())
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(temp(report.temperature)) \(report.place)")
                        .font(style.titleFont(max(11, side * 0.22)))
                        .lineLimit(1)
                    if let today = report.days.first {
                        Text("\(look.text) · \(temp(today.low))–\(temp(today.high))")
                            .font(style.font(max(10, side * 0.17)))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } else {
                Image(systemName: "cloud.sun").font(.system(size: side * 0.36)).foregroundStyle(.secondary)
                missing.font(style.font(max(10, side * 0.17))).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, side * 0.16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Clipboard

struct ClipboardWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var clipboard: ClipboardService
    @Environment(\.tactStyle) private var style
    @State private var copied: String?

    var body: some View {
        switch form {
        case .desktop:
            list(rows: widget.size == .small ? 3 : 4).padding(16)
        case .tile(let side):
            tile(side)
        case .card:
            VStack(alignment: .leading, spacing: 10) {
                list(rows: 8)
                HStack {
                    Text("Kept only in memory. Passwords are skipped.")
                        .font(style.font(10.5))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if !clipboard.items.isEmpty {
                        Button("Clear") { clipboard.clear() }.controlSize(.small)
                    }
                }
            }
            .padding(16)
        }
    }

    private func list(rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetCaption(symbol: "doc.on.clipboard", text: "Clipboard")
            if clipboard.items.isEmpty {
                Text("Copy some text and it shows up here.")
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
            }
            ForEach(clipboard.items.prefix(rows), id: \.self) { text in
                Button {
                    clipboard.copy(text)
                    copied = text
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if copied == text { copied = nil } }
                } label: {
                    HStack(spacing: 6) {
                        Text(text.replacingOccurrences(of: "\n", with: " "))
                            .font(style.font(12))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        Image(systemName: copied == text ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Copy again")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func tile(_ side: CGFloat) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: side * 0.3, weight: .medium))
            if widget.size == .medium, let first = clipboard.items.first {
                Text(first.replacingOccurrences(of: "\n", with: " "))
                    .font(style.font(max(9, side * 0.15)))
                    .lineLimit(1)
                    .padding(.horizontal, side * 0.12)
            } else {
                Text("\(clipboard.items.count)")
                    .font(style.font(side * 0.16, .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - File shelf

/// Drop files on it to keep them handy, drag them out again later.
struct FileShelfWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var model: TactModel
    @Environment(\.tactStyle) private var style
    @State private var targeted = false

    private var files: [URL] {
        (widget.options.shelfFiles ?? []).map(URL.init(fileURLWithPath:)).filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    var body: some View {
        content
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(style.accentTint, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .padding(4)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                FileDrop.urls(from: providers) { urls in add(urls) }
                return true
            }
    }

    @ViewBuilder
    private var content: some View {
        switch form {
        case .desktop:
            grid(columns: widget.size == .small ? 2 : 5, rows: 2).padding(14)
        case .tile(let side):
            tile(side)
        case .card:
            VStack(alignment: .leading, spacing: 10) {
                grid(columns: 4, rows: 4)
                HStack {
                    Text("Drop files here, drag them out when you need them.")
                        .font(style.font(10.5))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if !files.isEmpty {
                        Button("Clear") { model.updateWidget(widget.id) { $0.options.shelfFiles = [] } }
                            .controlSize(.small)
                    }
                }
            }
            .padding(16)
        }
    }

    private func add(_ urls: [URL]) {
        model.updateWidget(widget.id) { w in
            var list = w.options.shelfFiles ?? []
            for url in urls where !list.contains(url.path) { list.append(url.path) }
            w.options.shelfFiles = Array(list.suffix(24))
        }
    }

    private func remove(_ url: URL) {
        model.updateWidget(widget.id) { $0.options.shelfFiles?.removeAll { $0 == url.path } }
    }

    private func grid(columns: Int, rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetCaption(symbol: "tray", text: "Shelf")
            if files.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 22)).foregroundStyle(.secondary)
                    Text("Drop files here").font(style.font(12)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 8) {
                    ForEach(files.prefix(columns * rows), id: \.self) { url in
                        VStack(spacing: 2) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable()
                                .frame(width: 34, height: 34)
                            Text(url.lastPathComponent)
                                .font(style.font(9.5))
                                .lineLimit(1)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
                        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
                        .contextMenu {
                            Button("Open") { NSWorkspace.shared.open(url) }
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            Button("Remove from Shelf") { remove(url) }
                        }
                        .help(url.lastPathComponent)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func tile(_ side: CGFloat) -> some View {
        ZStack {
            if let first = files.last {
                Image(nsImage: NSWorkspace.shared.icon(forFile: first.path))
                    .resizable()
                    .padding(side * 0.16)
                    .onDrag { NSItemProvider(contentsOf: first) ?? NSItemProvider() }
                    .overlay(alignment: .topTrailing) {
                        if files.count > 1 {
                            BadgeDot(label: "\(files.count)", size: side * 0.28).padding(side * 0.05)
                        }
                    }
            } else {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: side * 0.34, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - System

struct SystemWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var system: SystemStatsService
    @Environment(\.tactStyle) private var style

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    private func tint(_ value: Double) -> Color {
        value > 0.85 ? .red : (value > 0.6 ? .orange : style.accentTint)
    }

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { small } else { medium }
        case .tile(let side):
            if widget.size == .small { tile(side) } else { wideTile(side) }
        case .card:
            medium.frame(height: 160)
        }
    }

    private func gauge(_ value: Double, _ title: String, size: CGFloat) -> some View {
        VStack(spacing: 4) {
            ZStack {
                RingView(progress: value, lineWidth: size * 0.1, tint: tint(value))
                Text(percent(value))
                    .font(style.font(size * 0.24, .semibold))
                    .monospacedDigit()
            }
            .frame(width: size, height: size)
            Text(title).font(style.font(11, .medium)).foregroundStyle(.secondary)
        }
    }

    private var network: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(SystemStatsService.rate(system.download), systemImage: "arrow.down")
            Label(SystemStatsService.rate(system.upload), systemImage: "arrow.up")
        }
        .font(style.font(11.5))
        .monospacedDigit()
        .labelStyle(.titleAndIcon)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetCaption(symbol: "cpu", text: "System")
            HStack(spacing: 14) {
                gauge(system.cpu, "CPU", size: 52)
                gauge(system.memory, "RAM", size: 52)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            network
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(spacing: 18) {
            gauge(system.cpu, "CPU", size: 70)
            gauge(system.memory, String(format: "RAM %.1f GB", system.memoryUsedGB), size: 70)
            VStack(alignment: .leading, spacing: 8) {
                Sparkline(values: system.cpuHistory, tint: style.accentTint).frame(height: 36)
                network
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tile(_ side: CGFloat) -> some View {
        ZStack {
            RingView(progress: system.memory, lineWidth: side * 0.06, tint: tint(system.memory).opacity(0.6))
                .padding(side * 0.08)
            RingView(progress: system.cpu, lineWidth: side * 0.07, tint: tint(system.cpu))
                .padding(side * 0.2)
            Text(percent(system.cpu))
                .font(style.font(side * 0.17, .semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .help("CPU inside, memory outside")
    }

    private func wideTile(_ side: CGFloat) -> some View {
        HStack(spacing: side * 0.12) {
            VStack(alignment: .leading, spacing: side * 0.05) {
                row("CPU", system.cpu, side: side)
                row("RAM", system.memory, side: side)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("↓ " + SystemStatsService.rate(system.download))
                Text("↑ " + SystemStatsService.rate(system.upload))
            }
            .font(style.font(max(9, side * 0.15)))
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, side * 0.14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func row(_ title: String, _ value: Double, side: CGFloat) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(style.font(max(9, side * 0.15), .medium))
                .frame(width: side * 0.42, alignment: .leading)
            ProgressBarView(progress: value, height: 4, tint: tint(value))
                .frame(width: side * 0.7, height: 4)
        }
    }
}
