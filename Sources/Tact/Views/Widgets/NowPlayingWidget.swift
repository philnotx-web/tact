import SwiftUI
import AppKit

struct NowPlayingWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm
    @ObservedObject private var power = PowerState.shared

    @EnvironmentObject private var player: NowPlayingService
    @Environment(\.tactStyle) private var style
    @State private var hovering = false

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { small } else { medium }
        case .tile(let side):
            if widget.size == .small { tile(side) } else { wideTile(side) }
        case .card:
            card
        }
    }

    // MARK: Text

    private var title: String { player.info?.title ?? "Not Playing" }

    private var subtitle: String {
        guard let info = player.info else { return "Play music or a video" }
        if !info.artist.isEmpty { return info.artist }
        if !info.album.isEmpty { return info.album }
        return player.appName
    }

    private var progressStyle: ProgressStyle { widget.options.progressStyle ?? .bar }
    private var showsAppIcon: Bool { widget.options.showsAppIcon ?? true }

    // MARK: Desktop

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ArtworkView(image: player.artwork, cornerRadius: 10)
                    .frame(width: 64, height: 64)
                Spacer(minLength: 4)
                PlaybackControls(size: 12, spacing: 0, showsSkip: false)
            }
            Spacer(minLength: 6)
            Text(title)
                .font(style.titleFont(13))
                .lineLimit(1)
            Text(subtitle)
                .font(style.font(12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.top, 1)
            timeline(showsTimes: false)
                .padding(.top, 8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            ArtworkView(image: player.artwork, cornerRadius: 12)
                .frame(width: 132, height: 132)
            VStack(alignment: .leading, spacing: 0) {
                sourceLabel
                Spacer(minLength: 4)
                Text(title)
                    .font(style.titleFont(15))
                    .lineLimit(1)
                Text(subtitle)
                    .font(style.font(13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.top, 2)
                timeline(showsTimes: true)
                    .padding(.top, 8)
                PlaybackControls(size: 12, spacing: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var sourceLabel: some View {
        HStack(spacing: 5) {
            if showsAppIcon, let icon = player.appIcon, player.info != nil {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 14, height: 14)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(player.info == nil ? "Now Playing" : player.appName)
                .font(style.titleFont(11))
                .lineLimit(1)
        }
        .foregroundStyle(.secondary)
    }

    private func timeline(showsTimes: Bool) -> some View {
        TimelineView(.animation(minimumInterval: 1, paused: power.reduced)) { context in
            let elapsed = player.info?.elapsed(at: context.date) ?? 0
            let duration = player.info?.duration ?? 0
            VStack(spacing: 3) {
                ProgressBarView(progress: duration > 0 ? elapsed / duration : 0, height: 4)
                if showsTimes {
                    HStack {
                        Text(Fmt.duration(elapsed))
                        Spacer()
                        Text(duration > 0 ? "-" + Fmt.duration(max(duration - elapsed, 0)) : "")
                    }
                    .font(style.font(10, .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Dock tiles

    private func tile(_ side: CGFloat) -> some View {
        ZStack {
            ArtworkView(image: player.artwork, cornerRadius: 0)
            if hovering {
                Rectangle().fill(Color.black.opacity(0.38))
                PlaybackControls(size: max(7, side * 0.15), spacing: 0, showsSkip: side >= 46)
                    .foregroundStyle(Color.white)
                    .environment(\.colorScheme, .dark)
            } else if let info = player.info {
                progressOverlay(side: side)
                if !info.isPlaying {
                    Image(systemName: "pause.fill")
                        .font(.system(size: side * 0.26, weight: .bold))
                        .foregroundStyle(Color.white)
                        .shadow(color: Color.black.opacity(0.5), radius: 3)
                }
            }
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .onHover { value in
            withAnimation(.easeOut(duration: 0.15)) { hovering = value }
        }
    }

    @ViewBuilder
    private func progressOverlay(side: CGFloat) -> some View {
        switch progressStyle {
        case .bar:
            TimelineView(.animation(minimumInterval: 1, paused: power.reduced)) { context in
                VStack {
                    Spacer()
                    ProgressBarView(progress: player.info?.progress(at: context.date) ?? 0, height: 3, tint: .white)
                        .shadow(color: Color.black.opacity(0.5), radius: 2)
                        .padding(.horizontal, side * 0.16)
                        .padding(.bottom, side * 0.12)
                }
            }
        case .ring:
            TimelineView(.animation(minimumInterval: 1, paused: power.reduced)) { context in
                RingView(progress: player.info?.progress(at: context.date) ?? 0, lineWidth: 2.5, tint: .white)
                    .padding(side * 0.08)
                    .shadow(color: Color.black.opacity(0.4), radius: 2)
            }
        case .hidden:
            EmptyView()
        }
    }

    private func wideTile(_ side: CGFloat) -> some View {
        let art = (side * 0.78).rounded()
        return HStack(spacing: side * 0.16) {
            ArtworkView(image: player.artwork, cornerRadius: side * 0.16)
                .frame(width: art, height: art)
            if hovering {
                PlaybackControls(size: max(9, side * 0.17), spacing: 2, showsSkip: true)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(style.titleFont(max(11, side * 0.22)))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(style.font(max(10, side * 0.19)))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if progressStyle != .hidden {
                        TimelineView(.animation(minimumInterval: 1, paused: power.reduced)) { context in
                            ProgressBarView(progress: player.info?.progress(at: context.date) ?? 0, height: 3)
                        }
                        .padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, (side - art) / 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { value in
            withAnimation(.easeOut(duration: 0.15)) { hovering = value }
        }
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            ArtworkView(image: player.artwork, cornerRadius: 14)
                .frame(width: Layout.cardWidth - 32, height: Layout.cardWidth - 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(style.titleFont(16))
                    .lineLimit(2)
                Text(subtitle)
                    .font(style.font(13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            timeline(showsTimes: true)
            PlaybackControls(size: 17, spacing: 16)
                .frame(maxWidth: .infinity)
            if player.info != nil {
                Divider().opacity(0.6)
                HStack(spacing: 8) {
                    if let icon = player.appIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 18, height: 18)
                    }
                    Text(player.appName)
                        .font(style.font(12, .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Open") { player.openSourceApp() }
                        .buttonStyle(.borderless)
                        .font(style.font(12, .medium))
                }
            }
        }
        .padding(16)
    }
}
