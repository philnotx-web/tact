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
                record(side: widget.desktopSize.width)
            } else {
                deck(size: widget.desktopSize, compact: false)
            }
        case .tile(let side):
            tile(side)
        case .card:
            deck(size: CGSize(width: Layout.cardWidth, height: 240), compact: false)
                .padding(.vertical, 2)
        }
    }

    private func deck(size: CGSize, compact: Bool) -> some View {
        let layout = DeckLayout(size: size, compact: compact)
        // Once a second is enough for the arm and the clock in the display.
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let info = player.info
            let progress = info?.progress(at: context.date) ?? 0
            let arm = hasTrack ? layout.playAngle(progress: progress) : layout.restAngle
            let picture = RecordPicture.image(
                diameter: layout.recordDiameter, artwork: hasTrack ? player.artwork : nil, kind: record,
                finish: finish, labelRadius: layout.labelRadius
            )
            TurntableArt(
                size: size,
                compact: compact,
                plinth: widget.options.deckPlinth == "noir",
                artwork: hasTrack ? player.artwork : nil,
                record: record,
                finish: finish,
                spot: spot,
                turning: AnyView(SpinningPicture(image: picture, spinning: playing && !power.reduced)),
                arm: arm,
                lift: hasTrack && !playing ? 1 : 0,
                playing: playing,
                title: info?.title ?? "",
                artist: subtitle,
                time: info.map { Fmt.duration($0.elapsed(at: context.date)) } ?? "",
                hasTrack: hasTrack,
                onToggle: { player.togglePlayPause() },
                onPrevious: { player.previous() },
                onNext: { player.next() },
                volume: volume.volume,
                onVolume: { VolumeService.shared.set($0) }
            )
            // The arm creeps on by itself, far too little per second to see. Animating that
            // would redraw the deck with every frame of the screen, so only jumps glide.
            .animation(.easeInOut(duration: 0.9), value: jumpKey(at: context.date))
            .animation(.easeInOut(duration: 0.9), value: playing)
            .animation(.easeInOut(duration: 1.1), value: trackKey)
        }
    }

    /// When the song must have begun, roughly: stays the same while it plays on, changes on a jump.
    private func jumpKey(at date: Date) -> Int {
        guard playing, let info = player.info else { return 0 }
        return Int((date.timeIntervalSince1970 - info.elapsed(at: date)) / 4)
    }

    private var subtitle: String {
        guard let info = player.info else { return "" }
        if !info.artist.isEmpty { return info.artist }
        if !info.album.isEmpty { return info.album }
        return player.appName
    }

    /// The small widget: the record alone, turning on the widget. A click plays or pauses.
    private func record(side: CGFloat) -> some View {
        let d = side - 26
        let picture = RecordPicture.image(
            diameter: d, artwork: hasTrack ? player.artwork : nil, kind: record, finish: finish,
            labelRadius: d * 0.5 * (record == .black ? 0.4 : 0.36), rim: false
        )
        return ZStack {
            SpinningPicture(image: picture, spinning: playing && !power.reduced)
                .frame(width: RecordPicture.side(d), height: RecordPicture.side(d))
            Circle()
                .fill(Color(white: 0.85))
                .frame(width: 6, height: 6)
                .shadow(color: .black.opacity(0.5), radius: 0.5, y: 0.5)
            if !playing {
                Image(systemName: hasTrack ? "play.fill" : "music.note")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.black.opacity(0.45)))
            }
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .onTapGesture { player.togglePlayPause() }
    }

    /// In the Dock: just the record, turning.
    private func tile(_ side: CGFloat) -> some View {
        let d = side * 0.9
        let picture = RecordPicture.image(
            diameter: d, artwork: hasTrack ? player.artwork : nil, kind: record, finish: finish,
            labelRadius: d * 0.5 * (record == .black ? 0.42 : 0.36), rim: false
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
