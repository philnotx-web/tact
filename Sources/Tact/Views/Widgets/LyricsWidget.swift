import SwiftUI
import AppKit

/// The words of the song that plays, line by line. In the Dock the line being sung and the
/// next one; on the desktop the whole flow, large with cover and controls beside it.
struct LyricsWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @ObservedObject private var lyrics = LyricsService.shared
    @ObservedObject private var power = PowerState.shared
    @EnvironmentObject private var player: NowPlayingService
    @Environment(\.tactStyle) private var style
    @Environment(\.surfaceVisible) private var visible
    @Environment(\.tactPreview) private var preview

    /// In the pages of the Tact window, while no song plays.
    private static let sample = ["Your song, line by line", "The words light up as they are sung", "And the next ones wait below"]
        .enumerated().map { LyricLine(id: $0.offset, time: Double($0.offset), text: $0.element) }

    private var rehearsing: Bool { preview && lyrics.lines.isEmpty }
    private var lines: [LyricLine] { rehearsing ? Self.sample : lyrics.lines }
    private var index: Int? { rehearsing ? 0 : lyrics.index }
    private var flows: Bool { rehearsing || lyrics.status == .synced }

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { stage(size: 19, pad: 18) } else { theatre }
        case .tile(let side):
            tile(side)
        case .card:
            card
        }
    }

    // MARK: Words

    /// Behind other windows and on low power the lines change without moving.
    private var still: Bool { !visible || power.reduced }

    /// Fades out at the top and the bottom.
    private var edges: LinearGradient {
        LinearGradient(stops: [.init(color: .clear, location: 0.02), .init(color: .black, location: 0.18),
                               .init(color: .black, location: 0.82), .init(color: .clear, location: 0.98)],
                       startPoint: .top, endPoint: .bottom)
    }

    /// Words without times: to scroll through.
    private func plainWords(_ size: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: size * 0.5) {
                ForEach(lyrics.lines) { Text($0.text).font(style.typeface.font(size: size, weight: .semibold)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, size * 1.2)
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    private var notice: String {
        switch lyrics.status {
        case .silent: return "Play a song to see its lyrics"
        case .loading: return "Looking for the lyrics…"
        case .instrumental: return "Instrumental"
        case .failed: return "The lyrics can't be reached right now"
        case .none, .synced, .plain: return "No lyrics for this one"
        }
    }

    @ViewBuilder
    private func words(_ size: CGFloat, pad: CGFloat, at part: CGFloat) -> some View {
        Group {
            if flows {
                LyricsFlow(lines: lines, index: index, dots: lyrics.dots, typeface: style.typeface, size: size, start: part,
                           still: still, onPick: { lyrics.play(from: $0) })
            } else if lyrics.status == .plain {
                plainWords(size * 0.8).mask(edges)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: lyrics.status == .instrumental ? "music.note" : "quote.bubble")
                        .font(.system(size: size * 1.1, weight: .semibold))
                    Text(notice)
                        .font(style.font(size * 0.62, .medium))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, pad)
    }

    // MARK: Desktop

    private func backdrop(_ radius: CGFloat) -> some View {
        LyricsBackdrop(artwork: player.artwork)
            .clipShape(RoundedRectangle(cornerRadius: style.radius(radius), style: .continuous))
    }

    private func stage(size: CGFloat, pad: CGFloat) -> some View {
        words(size, pad: pad, at: 0.24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(backdrop(22))
            .environment(\.colorScheme, .dark)
    }

    /// Like the full-screen player: the cover on the left, the words on the right.
    private var theatre: some View {
        HStack(spacing: 36) {
            VStack(alignment: .leading, spacing: 0) {
                CoverSlab(image: player.artwork, side: 184, cornerRadius: 9)
                Text(player.info?.title ?? "Not Playing")
                    .font(style.font(14, .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.top, 14)
                Text([player.info?.artist, player.info?.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " — "))
                    .font(style.font(12))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .padding(.top, 1)
                progress.padding(.top, 9)
                PlaybackControls(size: 15, spacing: 14)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
            }
            .frame(width: 184)
            words(25, pad: 0, at: 0.27)
        }
        .padding(.leading, 32)
        .padding(.trailing, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(backdrop(22))
        .clipShape(RoundedRectangle(cornerRadius: style.radius(22), style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private var progress: some View {
        TimelineView(.animation(minimumInterval: 1, paused: power.reduced || !visible || player.info?.isPlaying != true)) { context in
            let elapsed = player.info?.elapsed(at: context.date) ?? 0
            let duration = player.info?.duration ?? 0
            VStack(spacing: 3) {
                ProgressBarView(progress: duration > 0 ? elapsed / duration : 0, height: 4, tint: .white.opacity(0.85))
                HStack {
                    Text(Fmt.duration(elapsed))
                    Spacer()
                    Text(duration > 0 ? "-" + Fmt.duration(max(duration - elapsed, 0)) : "")
                }
                .font(style.font(10, .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    // MARK: Card

    private var card: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                ArtworkView(image: player.artwork, cornerRadius: 7)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(player.info?.title ?? "Not Playing")
                        .font(style.font(13, .semibold))
                        .foregroundStyle(.white)
                    Text(player.info?.artist ?? "")
                        .font(style.font(12))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                Spacer(minLength: 4)
                PlaybackControls(size: 13, spacing: 0, showsSkip: false)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            words(22, pad: 18, at: 0.22)
                .frame(height: 330)
        }
        .background(backdrop(22))
        .environment(\.colorScheme, .dark)
    }

    // MARK: Dock

    @ViewBuilder
    private func tile(_ side: CGFloat) -> some View {
        let wide = widget.size == .medium
        Group {
            if flows {
                LyricsTicker(lines: lines, index: index, dots: lyrics.dots, typeface: style.typeface,
                             room: CGSize(width: widget.tileWidth(side) - side * (wide ? 0.4 : 0.22), height: side), side: side, wide: wide, still: still)
            } else if wide {
                HStack(spacing: side * 0.16) {
                    Image(systemName: lyrics.status == .instrumental ? "music.note" : "quote.bubble")
                        .font(.system(size: side * 0.26, weight: .semibold))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(player.info?.title ?? "Lyrics").font(style.titleFont(max(11, side * 0.2)))
                        Text(player.info == nil ? "Play a song" : tileNotice)
                            .font(style.font(max(10, side * 0.17)))
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, side * 0.2)
            } else {
                Image(systemName: "quote.bubble")
                    .font(.system(size: side * 0.36, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(player.info?.isPlaying == false ? 0.6 : 1)
        .contentShape(Rectangle())
    }

    private var tileNotice: String {
        switch lyrics.status {
        case .loading: return "Looking for the lyrics…"
        case .instrumental: return "Instrumental"
        case .plain: return "Click for the lyrics"
        case .failed: return "No connection"
        default: return "No lyrics"
        }
    }
}
