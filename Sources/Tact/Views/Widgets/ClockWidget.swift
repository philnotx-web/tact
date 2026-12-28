import SwiftUI
import AppKit

struct ClockWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm
    @ObservedObject private var power = PowerState.shared

    @Environment(\.tactStyle) private var style
    @Environment(\.surfaceVisible) private var visible

    private var seconds: Bool { widget.options.clockSeconds ?? false }
    private var h24: Bool? { widget.options.clock24h }

    var body: some View {
        TimelineView(EverySecond(paused: power.reduced || !visible)) { context in
            let now = DemoStage.time(context.date)
            switch form {
            case .desktop:
                if widget.size == .small { small(now) } else { medium(now) }
            case .tile(let side):
                if widget.size == .small { tile(now, side: side) } else { wideTile(now, side: side) }
            case .card:
                medium(now)
                    .frame(height: 150)
            }
        }
    }

    private func timeText(_ date: Date, size: CGFloat) -> some View {
        Text(Fmt.clock(date, seconds: seconds, h24: h24))
            .font(style.font(size, .medium))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
    }

    private func small(_ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Fmt.weekday(date))
                .font(style.titleFont(13))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            timeText(date, size: seconds ? 34 : 44)
            Text(Fmt.longDate(date))
                .font(style.font(13))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func medium(_ date: Date) -> some View {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let dayProgress = date.timeIntervalSince(start) / 86_400
        let week = calendar.component(.weekOfYear, from: date)
        return HStack(spacing: 18) {
            small(date)
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    RingView(progress: dayProgress, lineWidth: 6, tint: .accentColor)
                    VStack(spacing: 0) {
                        Text("\(Int((dayProgress * 100).rounded(.down)))%")
                            .font(style.font(17, .semibold))
                            .monospacedDigit()
                        Text("of today")
                            .font(style.font(10))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 84, height: 84)
                Text("Week \(week)")
                    .font(style.font(12, .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.trailing, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func tile(_ date: Date, side: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(Fmt.shortWeekday(date).uppercased())
                .font(style.font(side * 0.15, .semibold))
                .foregroundStyle(.secondary)
            Text(Fmt.clock(date, seconds: false, h24: h24))
                .font(style.font(side * 0.27, .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(side * 0.08)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wideTile(_ date: Date, side: CGFloat) -> some View {
        HStack(spacing: side * 0.14) {
            timeText(date, size: side * 0.36)
            VStack(alignment: .leading, spacing: 1) {
                Text(Fmt.weekday(date))
                    .font(style.titleFont(max(10, side * 0.2)))
                    .lineLimit(1)
                Text(Fmt.dayMonth(date))
                    .font(style.font(max(10, side * 0.18)))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, side * 0.18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
