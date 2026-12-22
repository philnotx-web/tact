import SwiftUI
import AppKit

// MARK: - Turntable

/// Now Playing as a record player: the cover turns on the platter and the arm follows the song.
struct TurntableWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var player: NowPlayingService
    @ObservedObject private var volume = VolumeService.shared
    @ObservedObject private var power = PowerState.shared
    @Environment(\.tactStyle) private var style

    private var finish: NoirFinish { NoirFinish(rawValue: widget.options.noirFinish ?? "") ?? .graphite }
    private var record: RecordKind { RecordKind(rawValue: widget.options.recordKind ?? "") ?? .black }
    private var playing: Bool { player.info?.isPlaying == true }
    private var hasTrack: Bool { player.info != nil }
    /// The highlight of the look, unless it is too dark to read as the one spot of color.
    private var spot: Color {
        if let spot = style.spotColor, spot.luminance > 0.1 { return spot.color }
        return Color(red: 1.0, green: 0.37, blue: 0.1)
    }
    /// Changes when the song changes, so the arm swings back to the start.
    private var trackKey: String { (player.info?.title ?? "") + "|" + (player.info?.artist ?? "") }

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small {
                deck(.record, size: widget.desktopSize)
            } else {
                deck(widget.options.deckPlinth == "noir" ? .console : .surface, size: widget.desktopSize)
            }
        case .tile(let side):
            tile(side)
        case .card:
            deck(.surface, size: CGSize(width: Layout.cardWidth, height: Layout.cardWidth))
        }
    }

    private func deck(_ shape: DeckPlan.Shape, size: CGSize) -> some View {
        let info = player.info
        return TurntableModel(
            // A console of its own throws a shadow on the desk, past the widget's edge.
            plan: DeckPlan(shape: shape, size: size, margin: shape == .console ? Layout.panelMargin : 0),
            finish: DeckFinish(index: finish == .graphite ? 0 : finish == .prism ? 1 : 2,
                               spot: SculptLook.linear(RGBA(NSColor(spot)).simd), picture: record == .picture),
            spot: spot,
            artwork: hasTrack ? player.artwork : nil,
            playing: playing,
            hasTrack: hasTrack,
            title: info?.title ?? "",
            artist: subtitle,
            trackKey: trackKey,
            progress: { player.info?.progress(at: $0) ?? 0 },
            elapsed: { date in player.info.map { Fmt.duration($0.elapsed(at: date)) } ?? "" },
            volume: volume.volume,
            onToggle: { player.togglePlayPause() },
            onPrevious: { player.previous() },
            onNext: { player.next() },
            onVolume: { VolumeService.shared.set($0) }
        )
    }

    private var subtitle: String {
        guard let info = player.info else { return "" }
        if !info.artist.isEmpty { return info.artist }
        if !info.album.isEmpty { return info.album }
        return player.appName
    }

    /// In the Dock: just the record, turning.
    private func tile(_ side: CGFloat) -> some View {
        let d = side * 0.9
        let picture = RecordPicture.image(
            diameter: d, artwork: hasTrack ? player.artwork : nil, kind: record,
            labelRadius: d * 0.5 * (record == .black ? 0.42 : 0.36)
        )
        return ZStack {
            SpinningPicture(image: picture, spinning: playing && !power.reduced)
                .frame(width: RecordPicture.side(d), height: RecordPicture.side(d))
            Circle()
                .fill(Color(white: 0.85))
                .frame(width: max(3, side * 0.05), height: max(3, side * 0.05))
                .shadow(color: .black.opacity(0.5), radius: 0.5, y: 0.5)
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
    }
}

// MARK: - Big clock

/// The time bent from tubes of light, freestanding on the wallpaper.
struct BigClockWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    private var finish: NoirFinish { NoirFinish(rawValue: widget.options.noirFinish ?? "") ?? .graphite }
    private var showsDate: Bool { widget.options.clockDate ?? true }

    var body: some View {
        TimelineView(.everyMinute) { context in
            switch form {
            case .desktop:
                desktop(context.date)
            case .tile(let side):
                tile(side, context.date)
            case .card:
                card(context.date)
            }
        }
    }

    private func time(_ date: Date) -> String {
        Fmt.clock(date, seconds: false, h24: widget.options.clock24h)
    }

    private func dateLine(_ date: Date) -> String {
        "\(Fmt.weekday(date))  ·  \(Fmt.longDate(date))".uppercased()
    }

    private func desktop(_ date: Date) -> some View {
        let metrics = BigClockMetrics(digitHeight: widget.size == .small ? 104 : 190, date: showsDate)
        return VStack(alignment: .leading, spacing: metrics.dateGap) {
            TubeText(text: time(date), height: metrics.digitHeight, finish: finish)
                .transition(.opacity)
                .id(time(date))
            if showsDate {
                Text(dateLine(date))
                    .font(.system(size: metrics.dateSize, weight: .medium))
                    .tracking(metrics.dateSize * 0.32)
                    .foregroundStyle(Color.white.opacity(finish == .light ? 0.85 : 0.62))
                    .shadow(color: .black.opacity(0.7), radius: metrics.dateSize * 0.5, y: 1)
                    .padding(.leading, metrics.tube * 0.15)
                    .lineLimit(1)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: time(date))
        .padding(metrics.pad)
        .frame(width: metrics.size.width, height: metrics.size.height, alignment: .topLeading)
    }

    /// In the Dock: hours over minutes.
    private func tile(_ side: CGFloat, _ date: Date) -> some View {
        let parts = time(date).split(separator: ":").map(String.init)
        let height = side * 0.3
        return VStack(spacing: side * 0.07) {
            TubeText(text: parts.first ?? "", height: height, finish: finish, spill: false)
            TubeText(text: parts.last ?? "", height: height, finish: finish, spill: false)
        }
        .frame(width: side, height: side)
    }

    private func card(_ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            TubeText(text: time(date), height: 64, finish: finish)
                .padding(.top, 6)
            Text(dateLine(date))
                .font(.system(size: 11, weight: .medium))
                .tracking(3)
                .foregroundStyle(.secondary)
        }
        .padding(22)
        .frame(width: Layout.cardWidth, alignment: .leading)
    }
}
