import SwiftUI
import AppKit

struct EventWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm
    @ObservedObject private var power = PowerState.shared

    @EnvironmentObject private var calendar: CalendarService
    @Environment(\.tactStyle) private var style

    var body: some View {
        TimelineView(.animation(minimumInterval: 30, paused: power.reduced)) { context in
            content(now: context.date)
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if calendar.access == .granted {
            switch form {
            case .desktop:
                if widget.size == .small { small(now) } else { medium(now) }
            case .tile(let side):
                tile(now, side: side)
            case .card:
                card(now)
            }
        } else if case .tile(let side) = form {
            permissionTile(side)
        } else {
            permission
        }
    }

    // MARK: Pieces

    private func soon(_ event: CalendarEventInfo, _ now: Date) -> Bool {
        event.isOngoing(at: now) || event.start.timeIntervalSince(now) < 10 * 60
    }

    private func headline(_ event: CalendarEventInfo, _ now: Date) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(event.color.color)
                .frame(width: 7, height: 7)
            Text(Fmt.relative(event, now: now))
                .font(style.titleFont(12))
                .foregroundStyle(soon(event, now) ? Color.red : Color.secondary)
                .lineLimit(1)
        }
    }

    private var allDone: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetCaption(symbol: "calendar", text: "Next Event")
            Spacer(minLength: 0)
            Image(systemName: "checkmark.circle")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.secondary)
            Text("Nothing else today")
                .font(style.titleFont(14))
            Text("Enjoy the quiet.")
                .font(style.font(12))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func joinButton(_ event: CalendarEventInfo) -> some View {
        if let url = event.url {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                // "Join" only where it is certain that a meeting opens.
                (Outside.isMeeting(url) ? Label("Join", systemImage: "video.fill") : Label("Open Link", systemImage: "link"))
                    .font(style.font(11, .semibold))
            }
            .help(url.host ?? "")
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
    }

    // MARK: Desktop

    @ViewBuilder
    private func small(_ now: Date) -> some View {
        if let event = calendar.next(after: now) {
            VStack(alignment: .leading, spacing: 4) {
                headline(event, now)
                Text(event.title)
                    .font(style.titleFont(15))
                    .lineLimit(3)
                Spacer(minLength: 0)
                Text(Fmt.timeRange(event.start, event.end))
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
                if let location = event.location, !location.isEmpty {
                    Text(location)
                        .font(style.font(11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            allDone
        }
    }

    @ViewBuilder
    private func medium(_ now: Date) -> some View {
        let upcoming = calendar.upcoming(after: now, limit: 3)
        if let event = upcoming.first {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    headline(event, now)
                    Text(event.title)
                        .font(style.titleFont(16))
                        .lineLimit(2)
                    Text(Fmt.timeRange(event.start, event.end))
                        .font(style.font(12))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    joinButton(event)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Then")
                        .font(style.titleFont(11))
                        .foregroundStyle(.secondary)
                    if upcoming.count > 1 {
                        ForEach(upcoming.dropFirst()) { item in
                            HStack(alignment: .top, spacing: 6) {
                                Capsule()
                                    .fill(item.color.color)
                                    .frame(width: 3, height: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(style.font(12, .medium))
                                        .lineLimit(1)
                                    Text(Fmt.time(item.start))
                                        .font(style.font(11))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } else {
                        Text("Nothing after that")
                            .font(style.font(12))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: 120, alignment: .leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            allDone
        }
    }

    // MARK: Tile and card

    @ViewBuilder
    private func tile(_ now: Date, side: CGFloat) -> some View {
        let event = calendar.next(after: now)
        let wide = widget.size == .medium
        VStack(alignment: wide ? .leading : .center, spacing: 1) {
            if let event {
                Text(event.isOngoing(at: now) ? "now" : Fmt.shortCountdown(to: event.start, from: now))
                    .font(style.font(side * (wide ? 0.24 : 0.22), .semibold))
                    .foregroundStyle(soon(event, now) ? Color.red : Color.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(event.title)
                    .font(style.font(max(9, side * 0.16)))
                    .foregroundStyle(.secondary)
                    .lineLimit(wide ? 2 : 1)
            } else {
                Image(systemName: "calendar")
                    .font(.system(size: side * 0.3, weight: .regular))
                    .foregroundStyle(.secondary)
                if wide {
                    Text("Free")
                        .font(style.font(max(10, side * 0.18), .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(side * 0.12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: wide ? .leading : .center)
    }

    private func card(_ now: Date) -> some View {
        let upcoming = calendar.upcoming(after: now, limit: 4)
        return VStack(alignment: .leading, spacing: 12) {
            WidgetCaption(symbol: "calendar", text: "Coming up")
            if upcoming.isEmpty {
                Text("Nothing else today.")
                    .font(style.font(13))
                    .foregroundStyle(.secondary)
            }
            ForEach(upcoming) { event in
                HStack(alignment: .top, spacing: 10) {
                    Capsule()
                        .fill(event.color.color)
                        .frame(width: 4, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(style.titleFont(13))
                            .lineLimit(2)
                        Text("\(Fmt.relative(event, now: now)) · \(Fmt.timeRange(event.start, event.end))")
                            .font(style.font(11))
                            .foregroundStyle(soon(event, now) ? Color.red : Color.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    joinButton(event)
                }
            }
        }
        .padding(16)
    }

    // MARK: Permission

    /// A Dock tile has no room to ask. A click opens the card, which does.
    private func permissionTile(_ side: CGFloat) -> some View {
        HStack(spacing: side * 0.12) {
            Image(systemName: "calendar")
                .font(.system(size: side * 0.36, weight: .regular))
                .foregroundStyle(.secondary)
            if widget.size == .medium {
                Text("Next Event")
                    .font(style.titleFont(max(9, side * 0.2)))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var permission: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetCaption(symbol: "calendar", text: "Next Event")
            Spacer(minLength: 0)
            switch calendar.access {
            case .notDetermined:
                Text("See your next meeting here.")
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
                Button("Allow Calendar") { calendar.requestAccess() }
                    .controlSize(.small)
            case .denied:
                Text("Calendar access is off.")
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
                Button("Open Settings") { calendar.openPrivacySettings() }
                    .controlSize(.small)
            case .unavailable, .granted:
                Text("Calendar works in the built app.")
                    .font(style.font(12))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(form == .card ? 16 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
